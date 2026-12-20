package sync

import (
	"context"
	"errors"
	"fmt"
	"strings"
	"sync"
	"testing"
	"time"

	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
)

type fakeListenerConn struct {
	mu         sync.Mutex
	execCalls  []string
	notifCh    chan *pgconn.Notification
	dropCh     chan struct{}
	dropOnce   sync.Once
	closedCh   chan struct{}
	closeOnce  sync.Once
	closeCalls int
	execErr    error
}

func newFakeListenerConn() *fakeListenerConn {
	return &fakeListenerConn{
		notifCh:  make(chan *pgconn.Notification, 16),
		dropCh:   make(chan struct{}),
		closedCh: make(chan struct{}),
	}
}

func (c *fakeListenerConn) Exec(_ context.Context, sql string, _ ...any) (pgconn.CommandTag, error) {
	c.mu.Lock()
	c.execCalls = append(c.execCalls, sql)
	err := c.execErr
	c.mu.Unlock()
	if err != nil {
		return pgconn.CommandTag{}, err
	}
	return pgconn.NewCommandTag("LISTEN"), nil
}

func (c *fakeListenerConn) WaitForNotification(ctx context.Context) (*pgconn.Notification, error) {
	select {
	case n := <-c.notifCh:
		return n, nil
	case <-c.dropCh:
		return nil, errors.New("connection dropped")
	case <-c.closedCh:
		return nil, errors.New("connection closed")
	case <-ctx.Done():
		return nil, ctx.Err()
	}
}

func (c *fakeListenerConn) Close(_ context.Context) error {
	c.closeOnce.Do(func() {
		c.mu.Lock()
		c.closeCalls++
		c.mu.Unlock()
		close(c.closedCh)
	})
	return nil
}

func (c *fakeListenerConn) push(payload string) {
	c.notifCh <- &pgconn.Notification{Channel: "teilo_changes", Payload: payload}
}

func (c *fakeListenerConn) pushOn(channel, payload string) {
	c.notifCh <- &pgconn.Notification{Channel: channel, Payload: payload}
}

func (c *fakeListenerConn) drop() {
	c.dropOnce.Do(func() { close(c.dropCh) })
}

func (c *fakeListenerConn) closeCallsCount() int {
	c.mu.Lock()
	defer c.mu.Unlock()
	return c.closeCalls
}

func (c *fakeListenerConn) execSnapshot() []string {
	c.mu.Lock()
	defer c.mu.Unlock()
	return append([]string(nil), c.execCalls...)
}

type fakeDialer struct {
	mu       sync.Mutex
	attempts int
	fail     bool
	execErr  bool
	conns    []*fakeListenerConn
}

func (d *fakeDialer) dial(ctx context.Context, _ string) (ListenerConn, error) {
	d.mu.Lock()
	defer d.mu.Unlock()
	d.attempts++
	if d.fail {
		_ = ctx
		return nil, errors.New("dial failed")
	}
	conn := newFakeListenerConn()
	if d.execErr {
		conn.execErr = errors.New("listen failed")
	}
	d.conns = append(d.conns, conn)
	return conn, nil
}

func (d *fakeDialer) attemptCount() int {
	d.mu.Lock()
	defer d.mu.Unlock()
	return d.attempts
}

func (d *fakeDialer) setFail(fail bool) {
	d.mu.Lock()
	d.fail = fail
	d.mu.Unlock()
}

func (d *fakeDialer) conn(i int) *fakeListenerConn {
	d.mu.Lock()
	defer d.mu.Unlock()
	return d.conns[i]
}

func TestListenerConnectFailureMarksRearmAndEnsureRetriesOneAttempt(t *testing.T) {
	d := &fakeDialer{fail: true}
	notified := make(chan string, 4)
	l := newTestListenerWithTelemetry(t, d, "teilo_changes", func(p string) { notified <- p })
	ctx := context.Background()

	l.Start(ctx)
	if got := d.attemptCount(); got != 1 {
		t.Fatalf("dial attempts after Start = %d, want 1", got)
	}
	if l.Connected() {
		t.Fatal("Connected = true after failed connect")
	}
	if !l.RearmNeeded() {
		t.Fatal("RearmNeeded = false after failed connect")
	}
	time.Sleep(60 * time.Millisecond)
	if got := d.attemptCount(); got != 1 {
		t.Fatalf("dial attempts while idle after failure = %d, want 1 (no background retry)", got)
	}

	// Each Ensure makes exactly one attempt until one succeeds.
	l.Ensure(ctx)
	if got := d.attemptCount(); got != 2 {
		t.Fatalf("dial attempts after failed Ensure = %d, want 2", got)
	}
	d.setFail(false)
	l.Ensure(ctx)
	if got := d.attemptCount(); got != 3 {
		t.Fatalf("dial attempts after successful Ensure = %d, want 3", got)
	}
	waitForCondition(t, 2*time.Second, l.Connected, "listener connects on Ensure")
	if l.RearmNeeded() {
		t.Fatal("RearmNeeded = true after successful Ensure")
	}
	l.Ensure(ctx)
	if got := d.attemptCount(); got != 3 {
		t.Fatalf("dial attempts after Ensure while connected = %d, want 3", got)
	}
	execCalls := d.conn(0).execSnapshot()
	if len(execCalls) != 1 || execCalls[0] != "LISTEN teilo_changes" {
		t.Fatalf("LISTEN exec calls = %v, want [LISTEN teilo_changes]", execCalls)
	}
	l.Stop()
}

func newTestListenerWithTelemetry(t *testing.T, d *fakeDialer, channel string, onNotify func(string)) *Listener {
	t.Helper()
	l := NewListener("postgres://example", channel, onNotify, hubTestTelemetry(t), d.dial)
	l.ConnectTimeout = 100 * time.Millisecond
	return l
}

func TestListenerListenFailureMarksRearmAndClosesConnection(t *testing.T) {
	d := &fakeDialer{execErr: true}
	l := newTestListenerWithTelemetry(t, d, "teilo_changes", func(string) {})
	l.Start(context.Background())
	if l.Connected() || !l.RearmNeeded() {
		t.Fatalf("Connected/RearmNeeded = %v/%v, want false/true after LISTEN failure", l.Connected(), l.RearmNeeded())
	}
	if got := d.attemptCount(); got != 1 {
		t.Fatalf("dial attempts = %d, want 1", got)
	}
	if got := d.conn(0).closeCallsCount(); got != 1 {
		t.Fatalf("close calls after LISTEN failure = %d, want 1", got)
	}
	l.Stop()
}

func TestListenerDeliversNotificationsAndFiltersChannel(t *testing.T) {
	d := &fakeDialer{}
	notified := make(chan string, 8)
	l := newTestListenerWithTelemetry(t, d, "teilo_changes", func(p string) { notified <- p })
	ctx := context.Background()
	l.Start(ctx)
	waitForCondition(t, 2*time.Second, l.Connected, "listener connected")
	conn := d.conn(0)
	conn.push("{\"seq\":1}")
	select {
	case got := <-notified:
		if got != "{\"seq\":1}" {
			t.Fatalf("notify payload = %q, want seq 1", got)
		}
	case <-time.After(2 * time.Second):
		t.Fatal("notification not delivered")
	}
	// A fake notification on another channel is ignored.
	conn.pushOn("other_channel", "ignored")
	select {
	case got := <-notified:
		t.Fatalf("unexpected notification from another channel: %q", got)
	case <-time.After(80 * time.Millisecond):
	}
	l.Stop()
}

func TestListenerDropsConnectionAndRearmsOnlyOnEnsure(t *testing.T) {
	d := &fakeDialer{}
	notified := make(chan string, 8)
	l := newTestListenerWithTelemetry(t, d, "teilo_changes", func(p string) { notified <- p })
	ctx := context.Background()
	l.Start(ctx)
	waitForCondition(t, 2*time.Second, l.Connected, "listener connected")
	conn1 := d.conn(0)
	conn1.push("one")
	select {
	case <-notified:
	case <-time.After(2 * time.Second):
		t.Fatal("first notification not delivered")
	}

	conn1.drop()
	waitForCondition(t, 2*time.Second, func() bool {
		return !l.Connected() && l.RearmNeeded()
	}, "connection drop marks disconnected and needs rearm")
	time.Sleep(80 * time.Millisecond)
	if got := d.attemptCount(); got != 1 {
		t.Fatalf("dial attempts while idle after drop = %d, want 1 (no background reconnect loop)", got)
	}

	l.Ensure(ctx)
	waitForCondition(t, 2*time.Second, l.Connected, "listener resumes after Ensure")
	if l.RearmNeeded() {
		t.Fatal("RearmNeeded = true after rearm")
	}
	if got := d.attemptCount(); got != 2 {
		t.Fatalf("dial attempts after Ensure = %d, want 2", got)
	}
	d.conn(1).push("two")
	select {
	case got := <-notified:
		if got != "two" {
			t.Fatalf("notification after rearm = %q, want two", got)
		}
	case <-time.After(2 * time.Second):
		t.Fatal("notification after rearm not delivered")
	}
	l.Stop()
}

func TestListenerStopClosesConnectionAndPreventsReconnect(t *testing.T) {
	d := &fakeDialer{}
	l := newTestListenerWithTelemetry(t, d, "teilo_changes", func(string) {})
	ctx := context.Background()
	l.Start(ctx)
	waitForCondition(t, 2*time.Second, l.Connected, "listener connected")
	conn := d.conn(0)
	l.Stop()
	if l.Connected() {
		t.Fatal("Connected = true after Stop")
	}
	if got := conn.closeCallsCount(); got != 1 {
		t.Fatalf("close calls after Stop = %d, want 1", got)
	}
	l.Ensure(ctx)
	l.Start(ctx)
	time.Sleep(50 * time.Millisecond)
	if got := d.attemptCount(); got != 1 {
		t.Fatalf("dial attempts after Stop + Ensure/Start = %d, want 1", got)
	}
}

func TestListenerBoundedConnectAttemptUsesContext(t *testing.T) {
	start := time.Now()
	l := NewListener("postgres://example", "teilo_changes", func(string) {}, hubTestTelemetry(t),
		func(ctx context.Context, _ string) (ListenerConn, error) {
			select {
			case <-ctx.Done():
				return nil, ctx.Err()
			case <-time.After(2 * time.Second):
				return nil, errors.New("dial should have timed out")
			}
		})
	l.ConnectTimeout = 30 * time.Millisecond
	l.Start(context.Background())
	if elapsed := time.Since(start); elapsed > 500*time.Millisecond {
		t.Fatalf("bounded connect took %s, want <= 500ms", elapsed)
	}
	if l.Connected() || !l.RearmNeeded() {
		t.Fatalf("Connected/RearmNeeded = %v/%v, want false/true", l.Connected(), l.RearmNeeded())
	}
	l.Stop()
}

func TestChangesListenerParsesPayloadAndDedupes(t *testing.T) {
	f := newHubTestFixture(t)
	srv := newHubServer(t, f.hub, f.alice)
	alice := openSSE(t, srv.URL)
	alice.expectInitial(t)

	c := &ChangesListener{hub: f.hub}
	payload := fmt.Sprintf(`{"seq":77,"groups":["%s","%s","not-a-uuid"]}`, f.group1, f.group2)
	c.handleNotification(payload)
	alice.expectCursor(t, 77, 2*time.Second)

	// Repeating the same payload seq must not emit a second event.
	c.handleNotification(payload)
	alice.expectNoLine(t, 150*time.Millisecond)

	// Malformed payloads and payloads without valid groups are ignored safely.
	c.handleNotification("not-json")
	c.handleNotification(`{"seq":78,"groups":["not-a-uuid"]}`)
	c.handleNotification(`{"seq":79,"groups":[]}`)
	alice.expectNoLine(t, 100*time.Millisecond)

	// A new seq with a valid group delivers once even when the group repeats.
	c.handleNotification(fmt.Sprintf(`{"seq":80,"groups":["%s","%s"]}`, f.group1, f.group1))
	alice.expectCursor(t, 80, 2*time.Second)
}

func TestChangesListenerPostgresEndToEndAndDedupe(t *testing.T) {
	f := newHubTestFixture(t)
	dsn := f.pool.Config().ConnConfig.ConnString()
	if strings.TrimSpace(dsn) == "" {
		t.Fatal("pool ConnConfig has no connection string")
	}
	srv := newHubServer(t, f.hub, f.alice)
	alice := openSSE(t, srv.URL)
	alice.expectInitial(t)

	listener := NewChangesListener(dsn, f.hub, hubTestTelemetry(t))
	t.Cleanup(listener.Stop)
	ctx, cancel := context.WithTimeout(context.Background(), 10*time.Second)
	defer cancel()
	listener.Start(ctx)
	waitForCondition(t, 5*time.Second, listener.Connected, "changes listener connected")

	// A committed AppendChange produces teilo_changes notification only; the
	// listener must parse it and wake the connected active member.
	var seq int64
	if err := store.WithTx(ctx, f.pool, func(tx pgx.Tx, q *store.Queries) error {
		var err error
		seq, err = AppendChange(ctx, q, ChangeParam{
			GroupID:       f.group1,
			EntityType:    "group",
			EntityID:      f.group1,
			Op:            "upsert",
			EntityVersion: 1,
			ActorID:       f.alice,
		})
		return err
	}); err != nil {
		t.Fatalf("AppendChange: %v", err)
	}
	alice.expectCursor(t, seq, 5*time.Second)

	// Local publish for another seq followed by the matching Postgres
	// notification delivers exactly one cursor event for that seq.
	localSeq := seq + 1000
	f.hub.PublishLocal(localSeq, []uuid.UUID{f.group1})
	alice.expectCursor(t, localSeq, 2*time.Second)
	if _, err := f.pool.Exec(ctx, `SELECT pg_notify('teilo_changes', $1)`,
		fmt.Sprintf(`{"seq":%d,"groups":["%s"]}`, localSeq, f.group1)); err != nil {
		t.Fatalf("pg_notify duplicate: %v", err)
	}
	alice.expectNoLine(t, 250*time.Millisecond)

	listener.Stop()
	if listener.Connected() {
		t.Fatal("Connected = true after ChangesListener.Stop")
	}

	// Request wake and lazy ensure remain nil-safe and operable after start.
	c := NewChangesListener("", nil, nil)
	c.Ensure(ctx)
	c.WakeFromRequest(ctx)
	c.Stop()
}

func TestChangesListenerDedupesRepeatedLocalGroups(t *testing.T) {
	f := newHubTestFixture(t)
	srv := newHubServer(t, f.hub, f.alice)
	alice := openSSE(t, srv.URL)
	alice.expectInitial(t)
	seq := int64(900)
	f.hub.PublishLocal(seq, []uuid.UUID{f.group1, f.group1, f.group2})
	alice.expectCursor(t, seq, 2*time.Second)
	alice.expectNoLine(t, 120*time.Millisecond)
}

func TestHubPublishQueryUsesActiveMembersOnly(t *testing.T) {
	pool := testdb.NewPool(t)
	ctx := context.Background()
	userID := idgen.NewUUIDv7()
	other := idgen.NewUUIDv7()
	groupID := idgen.NewUUIDv7()
	for _, id := range []uuid.UUID{userID, other} {
		if _, err := pool.Exec(ctx, `INSERT INTO profiles (id, email, display_name, avatar_color, locale) VALUES ($1, $2, 'U', 0, 'en')`, id, id.String()+"@example.com"); err != nil {
			t.Fatalf("insert profile: %v", err)
		}
	}
	if _, err := pool.Exec(ctx, `INSERT INTO groups (id, name, currency, icon, color, simplify_debts, created_by) VALUES ($1, 'Trip', 'EUR', '', 0, true, $2)`, groupID, userID); err != nil {
		t.Fatalf("insert group: %v", err)
	}
	if _, err := pool.Exec(ctx, `INSERT INTO group_members (group_id, user_id, role, muted, version) VALUES ($1, $2, 'owner', false, 1)`, groupID, userID); err != nil {
		t.Fatalf("insert membership: %v", err)
	}
	ids, err := store.New(pool).ListActiveMemberIDsForGroups(ctx, []uuid.UUID{groupID, groupID})
	if err != nil {
		t.Fatalf("ListActiveMemberIDsForGroups: %v", err)
	}
	if len(ids) != 1 || ids[0] != userID {
		t.Fatalf("active member ids = %v, want [%s]", ids, userID)
	}
}

func TestListenerAndChangesListenerEdgeCases(t *testing.T) {
	var nilCtx context.Context
	var nilListener *Listener
	nilListener.Start(context.Background())
	nilListener.Ensure(context.Background())
	nilListener.Stop()
	if nilListener.Connected() || nilListener.RearmNeeded() {
		t.Fatal("nil Listener reported connected/rearm")
	}

	listener := NewListener("postgres://invalid", "bad channel", nil, nil, func(context.Context, string) (ListenerConn, error) {
		t.Fatal("dial should not be called for an invalid channel")
		return nil, errors.New("unreachable")
	})
	listener.Start(nilCtx)
	if listener.Connected() || !listener.RearmNeeded() {
		t.Fatalf("invalid channel listener connected=%v rearm=%v", listener.Connected(), listener.RearmNeeded())
	}
	listener.Stop()

	var nilChanges *ChangesListener
	nilChanges.Start(context.Background())
	nilChanges.Ensure(context.Background())
	nilChanges.WakeFromRequest(context.Background())
	nilChanges.Stop()
	if nilChanges.Connected() || nilChanges.RearmNeeded() {
		t.Fatal("nil ChangesListener reported connected/rearm")
	}
	empty := &ChangesListener{}
	empty.Start(context.Background())
	empty.Ensure(context.Background())
	empty.WakeFromRequest(context.Background())
	empty.Stop()
	if empty.Connected() || empty.RearmNeeded() {
		t.Fatal("empty ChangesListener reported connected/rearm")
	}

	c := &ChangesListener{}
	for _, payload := range []string{"{invalid", `{"seq":0}`, `{"seq":1,"groups":["not-a-uuid"]}`, `{"seq":1,"groups":["00000000-0000-0000-0000-000000000000"]}`} {
		c.handleNotification(payload)
	}
}
