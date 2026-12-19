package sync

import (
	"context"
	"encoding/json"
	"regexp"
	"strings"
	"sync"
	"sync/atomic"
	"time"

	"github.com/adhupraba/teilo/server/internal/obs"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
)

const (
	changesChannel        = "teilo_changes"
	defaultConnectTimeout = 5 * time.Second
	listenerCloseTimeout  = time.Second
)

var channelNameRe = regexp.MustCompile(`^[A-Za-z_][A-Za-z0-9_]*$`)

// ListenerConn is the minimal dedicated-connection surface used by Listener.
// *pgx.Conn satisfies it; tests may supply a fake through DialFunc.
type ListenerConn interface {
	Exec(ctx context.Context, sql string, arguments ...any) (pgconn.CommandTag, error)
	WaitForNotification(ctx context.Context) (*pgconn.Notification, error)
	Close(ctx context.Context) error
}

// DialFunc opens one dedicated Postgres connection for LISTEN. It must be
// distinct from the shared pool so an idle or dropped LISTEN session never
// consumes a pool slot.
type DialFunc func(ctx context.Context, dsn string) (ListenerConn, error)

func defaultDial(ctx context.Context, dsn string) (ListenerConn, error) {
	conn, err := pgx.Connect(ctx, dsn)
	if err != nil {
		return nil, err
	}
	return conn, nil
}

// Listener owns one dedicated Postgres LISTEN connection. It never runs a
// background reconnect loop: Start makes one attempt, a connection error or
// close marks the listener disconnected and needing rearm, and Ensure makes a
// single bounded reconnect attempt when the next request wakes the process.
type Listener struct {
	dsn       string
	channel   string
	onNotify  func(payload string)
	telemetry *obs.Telemetry
	dial      DialFunc

	// ConnectTimeout bounds one connect + LISTEN attempt; tests may shorten it.
	ConnectTimeout time.Duration

	connected   atomic.Bool
	rearmNeeded atomic.Bool
	stopped     atomic.Bool

	mu         sync.Mutex
	conn       ListenerConn
	loopCancel context.CancelFunc
	gen        uint64
	wg         sync.WaitGroup
}

// NewListener constructs a lazy LISTEN listener for channel. A nil dial uses
// pgx.Connect on dsn.
func NewListener(dsn, channel string, onNotify func(payload string), telemetry *obs.Telemetry, dial DialFunc) *Listener {
	if dial == nil {
		dial = defaultDial
	}
	return &Listener{
		dsn:            dsn,
		channel:        channel,
		onNotify:       onNotify,
		telemetry:      telemetry,
		dial:           dial,
		ConnectTimeout: defaultConnectTimeout,
	}
}

// Start attempts one initial dedicated connect + LISTEN and starts the read
// loop on success. It returns immediately; failures leave the listener marked
// as disconnected and needing rearm until a later Ensure.
func (l *Listener) Start(ctx context.Context) {
	if l == nil {
		return
	}
	l.connect(ctx)
}

// Ensure attempts one bounded reconnect only when not currently connected.
// Repeated requests or notifications call this; there is no background retry.
func (l *Listener) Ensure(ctx context.Context) {
	if l == nil || l.stopped.Load() || l.connected.Load() {
		return
	}
	l.connect(ctx)
}

// Stop cancels the read loop, closes the dedicated connection and prevents any
// later Start or Ensure from reconnecting.
func (l *Listener) Stop() {
	if l == nil {
		return
	}
	l.mu.Lock()
	l.stopped.Store(true)
	l.connected.Store(false)
	l.rearmNeeded.Store(false)
	l.gen++
	cancel := l.loopCancel
	l.loopCancel = nil
	l.conn = nil
	l.mu.Unlock()

	if cancel != nil {
		cancel()
	}
	// The read loop owns the dedicated connection and closes it after its
	// WaitForNotification call returns, so avoid closing it concurrently.
	l.wg.Wait()
}

// Connected reports whether the dedicated LISTEN session is currently open.
func (l *Listener) Connected() bool {
	if l == nil {
		return false
	}
	return l.connected.Load()
}

// RearmNeeded reports whether a connect or read-loop failure left the listener
// waiting for the next request-driven Ensure.
func (l *Listener) RearmNeeded() bool {
	if l == nil {
		return false
	}
	return l.rearmNeeded.Load()
}

func (l *Listener) connect(ctx context.Context) {
	if l == nil {
		return
	}
	if ctx == nil {
		ctx = context.Background()
	}
	l.mu.Lock()
	defer l.mu.Unlock()
	if l.stopped.Load() || l.connected.Load() {
		return
	}
	channel := strings.TrimSpace(l.channel)
	if !channelNameRe.MatchString(channel) {
		l.markDisconnected()
		l.logWarn("listener_invalid_channel")
		return
	}
	timeout := l.ConnectTimeout
	if timeout <= 0 {
		timeout = defaultConnectTimeout
	}
	dialCtx, cancel := context.WithTimeout(ctx, timeout)
	defer cancel()

	conn, err := l.dial(dialCtx, l.dsn)
	if err != nil {
		l.markDisconnected()
		l.logWarn("listener_connect_failed")
		return
	}
	if _, err := conn.Exec(dialCtx, "LISTEN "+channel); err != nil {
		l.closeConn(conn)
		l.markDisconnected()
		l.logWarn("listener_listen_failed")
		return
	}

	l.gen++
	gen := l.gen
	loopCtx, loopCancel := context.WithCancel(context.Background())
	l.conn = conn
	l.loopCancel = loopCancel
	l.connected.Store(true)
	l.rearmNeeded.Store(false)
	l.wg.Add(1)
	go l.readLoop(loopCtx, conn, gen, channel)
}

func (l *Listener) markDisconnected() {
	l.connected.Store(false)
	if !l.stopped.Load() {
		l.rearmNeeded.Store(true)
	}
}

func (l *Listener) readLoop(ctx context.Context, conn ListenerConn, gen uint64, channel string) {
	defer l.wg.Done()
	for {
		select {
		case <-ctx.Done():
			l.connectionEnded(conn, gen)
			return
		default:
		}
		notification, err := conn.WaitForNotification(ctx)
		if err != nil {
			l.connectionEnded(conn, gen)
			if ctx.Err() == nil {
				l.logWarn("listener_read_failed")
			}
			return
		}
		if notification == nil || notification.Channel != channel {
			continue
		}
		if l.onNotify != nil {
			l.onNotify(notification.Payload)
		}
	}
}

func (l *Listener) connectionEnded(conn ListenerConn, gen uint64) {
	l.mu.Lock()
	if l.gen == gen {
		l.conn = nil
		if l.loopCancel != nil {
			l.loopCancel()
			l.loopCancel = nil
		}
		l.markDisconnected()
	}
	l.mu.Unlock()
	l.closeConn(conn)
}

func (l *Listener) closeConn(conn ListenerConn) {
	if conn == nil {
		return
	}
	closeCtx, cancel := context.WithTimeout(context.Background(), listenerCloseTimeout)
	_ = conn.Close(closeCtx)
	cancel()
}

func (l *Listener) logWarn(msg string) {
	if l == nil || l.telemetry == nil || l.telemetry.Logger == nil {
		return
	}
	l.telemetry.Logger.Warn(msg)
}

// ChangesListener parses teilo_changes payloads and forwards them to a Hub.
// It is the composition of the generic Listener with the change-log payload
// contract {"seq": N, "groups": ["<uuid>"]}.
type ChangesListener struct {
	hub      *Hub
	listener *Listener
}

// NewChangesListener constructs the teilo_changes listener backed by a
// dedicated LISTEN connection.
func NewChangesListener(dsn string, hub *Hub, telemetry *obs.Telemetry) *ChangesListener {
	c := &ChangesListener{hub: hub}
	c.listener = NewListener(dsn, changesChannel, c.handleNotification, telemetry, nil)
	return c
}

// Start performs one initial connect + LISTEN for teilo_changes.
func (c *ChangesListener) Start(ctx context.Context) {
	if c == nil || c.listener == nil {
		return
	}
	c.listener.Start(ctx)
}

// Ensure lazily re-arms the listener after a queued request wakes the DB.
func (c *ChangesListener) Ensure(ctx context.Context) {
	if c == nil || c.listener == nil {
		return
	}
	c.listener.Ensure(ctx)
}

// WakeFromRequest is the request-middleware wake callback for the changes
// listener; it attempts at most one bounded re-arm.
func (c *ChangesListener) WakeFromRequest(ctx context.Context) {
	c.Ensure(ctx)
}

// Stop closes the dedicated listen connection.
func (c *ChangesListener) Stop() {
	if c == nil || c.listener == nil {
		return
	}
	c.listener.Stop()
}

// Connected reports whether the teilo_changes listener is currently open.
func (c *ChangesListener) Connected() bool {
	if c == nil || c.listener == nil {
		return false
	}
	return c.listener.Connected()
}

// RearmNeeded reports whether the listener needs a lazy Ensure.
func (c *ChangesListener) RearmNeeded() bool {
	if c == nil || c.listener == nil {
		return false
	}
	return c.listener.RearmNeeded()
}

func (c *ChangesListener) handleNotification(payload string) {
	if c == nil || c.hub == nil {
		return
	}
	var message changeNotification
	if err := json.Unmarshal([]byte(payload), &message); err != nil {
		return
	}
	if message.Seq <= 0 {
		return
	}
	groups := make([]uuid.UUID, 0, len(message.Groups))
	for _, raw := range message.Groups {
		id, err := uuid.Parse(strings.TrimSpace(raw))
		if err != nil || id == uuid.Nil {
			continue
		}
		groups = append(groups, id)
	}
	if len(groups) == 0 {
		return
	}
	c.hub.Publish(message.Seq, groups)
}
