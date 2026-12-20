// Package sync owns the change-log write path, pull/bootstrap snapshots and
// realtime wake-ups for Teilo. This initial file provides the serialized
// change-log writer shared by all mutations.
package sync

import (
	"context"
	"encoding/json"
	"fmt"
	stdsync "sync"

	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/google/uuid"
)

// ChangeParam describes one change_log row to append.
type ChangeParam struct {
	GroupID       uuid.UUID
	EntityType    string
	EntityID      uuid.UUID
	Op            string
	EntityVersion int
	ActorID       uuid.UUID
}

// CommitEvent identifies one change-log row written by a transaction so an
// in-process SSE hub can publish a cursor wake-up after the transaction commits.
type CommitEvent struct {
	Seq     int64
	GroupID uuid.UUID
}

// CommitEvents collects change-log events for a single request/transaction.
// It is safe for concurrent use because callbacks may fan out profile changes.
type CommitEvents struct {
	mu     stdsync.Mutex
	events []CommitEvent
}

// CommitCollector is an alias for CommitEvents, matching the shared
// conventions used across phases.
type CommitCollector = CommitEvents

// Append adds an event to the collector.
func (c *CommitEvents) Append(ev CommitEvent) {
	if c == nil {
		return
	}
	c.mu.Lock()
	c.events = append(c.events, ev)
	c.mu.Unlock()
}

// Events returns a copy of the collected events.
func (c *CommitEvents) Events() []CommitEvent {
	if c == nil {
		return nil
	}
	c.mu.Lock()
	defer c.mu.Unlock()
	if len(c.events) == 0 {
		return nil
	}
	out := make([]CommitEvent, len(c.events))
	copy(out, c.events)
	return out
}

type commitCollectorKey struct{}

// WithCommitCollector stores a collector in ctx so AppendChange can record the
// committed sequence/group pairs for the request.
func WithCommitCollector(ctx context.Context, collector *CommitEvents) context.Context {
	if ctx == nil {
		ctx = context.Background()
	}
	if collector == nil {
		return ctx
	}
	return context.WithValue(ctx, commitCollectorKey{}, collector)
}

// CommitCollectorFromContext returns the collector attached to ctx, if any.
func CommitCollectorFromContext(ctx context.Context) *CommitEvents {
	if ctx == nil {
		return nil
	}
	collector, _ := ctx.Value(commitCollectorKey{}).(*CommitEvents)
	return collector
}

// AppendChangeHooks carries optional test synchronization callbacks around the
// change-log advisory lock acquisition. Production callers leave these unset;
// tests attach them via WithAppendChangeHooks to force overlapping
// transactions deterministically.
type AppendChangeHooks struct {
	BeforeLock func(context.Context)
	AfterLock  func(context.Context)
}

type appendChangeHooksKey struct{}

// WithAppendChangeHooks attaches test synchronization callbacks to ctx.
func WithAppendChangeHooks(ctx context.Context, hooks AppendChangeHooks) context.Context {
	if ctx == nil {
		ctx = context.Background()
	}
	return context.WithValue(ctx, appendChangeHooksKey{}, hooks)
}

func appendChangeHooksFromContext(ctx context.Context) AppendChangeHooks {
	if ctx == nil {
		return AppendChangeHooks{}
	}
	hooks, _ := ctx.Value(appendChangeHooksKey{}).(AppendChangeHooks)
	return hooks
}

type changeNotification struct {
	Seq    int64    `json:"seq"`
	Groups []string `json:"groups"`
}

// AppendChange writes a change_log row and its pg_notify inside the caller's
// transaction. A transaction-scoped advisory lock (0x7465696c6f, "teilo") is
// acquired before the first insert and held to commit, so sequence allocation
// order can never invert relative to commit order. Any CommitCollector in ctx
// receives the allocated (seq, group_id) pair.
func AppendChange(ctx context.Context, q *store.Queries, p ChangeParam) (int64, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	if q == nil {
		return 0, fmt.Errorf("sync: nil queries")
	}
	hooks := appendChangeHooksFromContext(ctx)
	if hooks.BeforeLock != nil {
		hooks.BeforeLock(ctx)
	}
	if err := q.AcquireChangeLogLock(ctx); err != nil {
		return 0, fmt.Errorf("acquire change log lock: %w", err)
	}
	if hooks.AfterLock != nil {
		hooks.AfterLock(ctx)
	}
	seq, err := q.InsertChangeLog(ctx, store.InsertChangeLogParams{
		GroupID:       p.GroupID,
		EntityType:    p.EntityType,
		EntityID:      p.EntityID,
		Op:            p.Op,
		EntityVersion: int32(p.EntityVersion), // #nosec G115 -- entity versions are bounded by the int32 schema column.
		ActorID:       p.ActorID,
	})
	if err != nil {
		return 0, fmt.Errorf("insert change log: %w", err)
	}
	payload, err := json.Marshal(changeNotification{
		Seq:    seq,
		Groups: []string{p.GroupID.String()},
	})
	if err != nil {
		return 0, fmt.Errorf("marshal change notification: %w", err)
	}
	if err := q.NotifyTeiloChanges(ctx, string(payload)); err != nil {
		return 0, fmt.Errorf("notify teilo_changes: %w", err)
	}
	if collector := CommitCollectorFromContext(ctx); collector != nil {
		collector.Append(CommitEvent{Seq: seq, GroupID: p.GroupID})
	}
	return seq, nil
}
