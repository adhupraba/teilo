package sync

import (
	"context"
	"errors"
	"fmt"
	"net/http"
	"sync"
	"time"

	"github.com/adhupraba/teilo/server/internal/obs"
	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5/pgxpool"
)

const (
	defaultHeartbeatInterval = 25 * time.Second
	defaultWriteTimeout      = 5 * time.Second
	hubPublishQueryTimeout   = 5 * time.Second
	sseEventBufferSize       = 16
	hubSeenSeqCapacity       = 128
)

// Hub fans committed change-log cursors out to authenticated SSE clients. It
// keeps no database connection of its own: Publish and PublishLocal resolve
// active group members through the shared pool with a bounded query context,
// intersect them with the connected user set, and deliver at most one cursor
// event per connection per batch. Recent sequence numbers are deduplicated
// with a small mutex-protected ring so an in-process local publish and the
// matching LISTEN/NOTIFY notification deliver only once.
type Hub struct {
	telemetry *obs.Telemetry

	// HeartbeatInterval is the in-process comment interval; tests may shorten
	// it. The default is 25 seconds and heartbeats never touch the database.
	HeartbeatInterval time.Duration
	// WriteTimeout bounds each SSE write; a slow client is dropped when the
	// deadline expires or its bounded event buffer fills.
	WriteTimeout time.Duration

	mu      sync.Mutex
	clients map[uuid.UUID]map[*sseClient]struct{}

	dedupeMu  sync.Mutex
	seenSeq   [hubSeenSeqCapacity]int64
	seenCount int
	seenPos   int

	lookupMembers func(ctx context.Context, groupIDs []uuid.UUID) ([]uuid.UUID, error)
}

type sseClient struct {
	userID    uuid.UUID
	events    chan []byte
	done      chan struct{}
	closeOnce sync.Once
}

func (c *sseClient) close() {
	c.closeOnce.Do(func() { close(c.done) })
}

// NewHub constructs an SSE hub. A nil pool or telemetry is safe: a nil pool
// makes Publish/PublishLocal no-ops and nil telemetry skips logging/metrics.
func NewHub(pool *pgxpool.Pool, telemetry *obs.Telemetry) *Hub {
	h := &Hub{
		telemetry:         telemetry,
		HeartbeatInterval: defaultHeartbeatInterval,
		WriteTimeout:      defaultWriteTimeout,
		clients:           make(map[uuid.UUID]map[*sseClient]struct{}),
	}
	if pool != nil {
		h.lookupMembers = func(ctx context.Context, groupIDs []uuid.UUID) ([]uuid.UUID, error) {
			return store.New(pool).ListActiveMemberIDsForGroups(ctx, groupIDs)
		}
	}
	return h
}

// Publish resolves active members for groupIDs and writes one cursor event to
// each connected member. It is called by the Postgres changes listener.
func (h *Hub) Publish(seq int64, groupIDs []uuid.UUID) {
	h.publish(seq, groupIDs)
}

// PublishLocal is the post-commit in-process publish path. It uses the same
// member resolution and sequence deduplication as Publish, without waiting for
// a pg_notify round trip.
func (h *Hub) PublishLocal(seq int64, groupIDs []uuid.UUID) {
	h.publish(seq, groupIDs)
}

func (h *Hub) publish(seq int64, groupIDs []uuid.UUID) {
	if h == nil || len(groupIDs) == 0 {
		return
	}
	// Avoid querying the database while no SSE client is connected.
	h.mu.Lock()
	hasClients := len(h.clients) > 0
	h.mu.Unlock()
	if !hasClients {
		return
	}
	groups := uniqueGroupIDs(groupIDs)
	if len(groups) == 0 || h.lookupMembers == nil {
		return
	}
	ctx, cancel := context.WithTimeout(context.Background(), hubPublishQueryTimeout)
	defer cancel()
	members, err := h.lookupMembers(ctx, groups)
	if err != nil {
		if h.telemetry != nil && h.telemetry.Logger != nil {
			h.telemetry.Logger.Warn("sse_publish_failed")
		}
		return
	}
	if len(members) == 0 {
		return
	}

	h.mu.Lock()
	recipients := make([]*sseClient, 0)
	seenUsers := make(map[uuid.UUID]struct{}, len(members))
	for _, userID := range members {
		if _, ok := seenUsers[userID]; ok {
			continue
		}
		seenUsers[userID] = struct{}{}
		for client := range h.clients[userID] {
			recipients = append(recipients, client)
		}
	}
	h.mu.Unlock()
	if len(recipients) == 0 {
		return
	}
	// Mark the sequence only when at least one member will be notified; this
	// keeps unrelated notifications that share a seq number from suppressing a
	// real wake-up.
	if !h.markSeqSeen(seq) {
		return
	}
	payload := []byte(fmt.Sprintf("event: cursor\ndata: {\"seq\": %d}\n\n", seq))
	for _, client := range recipients {
		h.deliver(client, payload)
	}
}

func uniqueGroupIDs(groupIDs []uuid.UUID) []uuid.UUID {
	seen := make(map[uuid.UUID]struct{}, len(groupIDs))
	out := make([]uuid.UUID, 0, len(groupIDs))
	for _, id := range groupIDs {
		if id == uuid.Nil {
			continue
		}
		if _, ok := seen[id]; ok {
			continue
		}
		seen[id] = struct{}{}
		out = append(out, id)
	}
	return out
}

func (h *Hub) markSeqSeen(seq int64) bool {
	h.dedupeMu.Lock()
	defer h.dedupeMu.Unlock()
	for i := 0; i < h.seenCount; i++ {
		if h.seenSeq[i] == seq {
			return false
		}
	}
	if h.seenCount < len(h.seenSeq) {
		h.seenSeq[h.seenCount] = seq
		h.seenCount++
	} else {
		h.seenSeq[h.seenPos] = seq
		h.seenPos = (h.seenPos + 1) % len(h.seenSeq)
	}
	return true
}

func (h *Hub) deliver(client *sseClient, payload []byte) {
	select {
	case <-client.done:
		return
	default:
	}
	select {
	case client.events <- payload:
	case <-client.done:
	default:
		h.dropClient(client)
	}
}

func (h *Hub) dropClient(client *sseClient) {
	h.mu.Lock()
	if clients := h.clients[client.userID]; clients != nil {
		delete(clients, client)
		if len(clients) == 0 {
			delete(h.clients, client.userID)
		}
	}
	h.mu.Unlock()
	client.close()
}

func (h *Hub) register(client *sseClient) {
	h.mu.Lock()
	if h.clients == nil {
		h.clients = make(map[uuid.UUID]map[*sseClient]struct{})
	}
	clients := h.clients[client.userID]
	if clients == nil {
		clients = make(map[*sseClient]struct{})
		h.clients[client.userID] = clients
	}
	clients[client] = struct{}{}
	h.mu.Unlock()
	h.addSSEConnections(1)
}

func (h *Hub) unregister(client *sseClient) {
	h.mu.Lock()
	if clients := h.clients[client.userID]; clients != nil {
		if _, ok := clients[client]; ok {
			delete(clients, client)
			if len(clients) == 0 {
				delete(h.clients, client.userID)
			}
		}
	}
	h.mu.Unlock()
	client.close()
	h.addSSEConnections(-1)
}

func (h *Hub) addSSEConnections(delta int) {
	if h == nil || h.telemetry == nil || h.telemetry.Metrics == nil {
		return
	}
	h.telemetry.Metrics.AddSSEConnections(delta)
}

// ServeHTTP registers the authenticated user's SSE stream, sends the initial
// connected comment, writes 25 s heartbeat comments from an in-process ticker,
// and removes the stream when the request context ends. It never queries the
// database itself.
func (h *Hub) ServeHTTP(w http.ResponseWriter, r *http.Request, userID uuid.UUID) {
	if h == nil || w == nil || r == nil || userID == uuid.Nil {
		return
	}
	heartbeat := h.HeartbeatInterval
	if heartbeat <= 0 {
		heartbeat = defaultHeartbeatInterval
	}
	writeTimeout := h.WriteTimeout
	if writeTimeout <= 0 {
		writeTimeout = defaultWriteTimeout
	}

	header := w.Header()
	header.Set("Content-Type", "text/event-stream")
	header.Set("Cache-Control", "no-cache")
	header.Set("Connection", "keep-alive")
	header.Set("X-Accel-Buffering", "no")

	controller := http.NewResponseController(w)
	client := &sseClient{
		userID: userID,
		events: make(chan []byte, sseEventBufferSize),
		done:   make(chan struct{}),
	}
	h.register(client)
	defer h.unregister(client)

	if err := writeSSEChunk(controller, w, []byte(": connected\n\n"), writeTimeout); err != nil {
		return
	}
	ticker := time.NewTicker(heartbeat)
	defer ticker.Stop()

	for {
		select {
		case <-r.Context().Done():
			return
		case <-client.done:
			return
		case <-ticker.C:
			if err := writeSSEChunk(controller, w, []byte(": heartbeat\n\n"), writeTimeout); err != nil {
				return
			}
		case payload := <-client.events:
			if err := writeSSEChunk(controller, w, payload, writeTimeout); err != nil {
				return
			}
		}
	}
}

func writeSSEChunk(controller *http.ResponseController, w http.ResponseWriter, chunk []byte, timeout time.Duration) error {
	_ = controller.SetWriteDeadline(time.Now().Add(timeout))
	if _, err := w.Write(chunk); err != nil {
		return err
	}
	if err := controller.Flush(); err != nil && !errors.Is(err, http.ErrNotSupported) {
		return err
	}
	return nil
}
