package idempotency

import (
	"bytes"
	"context"
	"encoding/json"
	"errors"
	"strings"
	"sync"
	"testing"
	"time"

	"net/http"

	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
)

func setupIdempotencyPool(t *testing.T) (*pgxpool.Pool, uuid.UUID) {
	t.Helper()
	pool := testdb.NewPool(t)
	userID := idgen.NewUUIDv7()
	if _, err := pool.Exec(context.Background(), `INSERT INTO profiles (id, email, display_name, avatar_color, locale) VALUES ($1, 'alice@example.com', 'Alice', 0, 'en')`, userID); err != nil {
		t.Fatalf("insert profile: %v", err)
	}
	return pool, userID
}

func TestRunReplaysStoredResponseWithoutExecutingHandler(t *testing.T) {
	pool, userID := setupIdempotencyPool(t)
	ctx := context.Background()
	key := idgen.NewUUIDv7().String()
	req := Request{UserID: userID, Key: key, Method: "POST", RouteTemplate: "/v1/groups"}
	calls := 0
	fn := func(ctx context.Context, tx pgx.Tx, q *store.Queries) (Outcome, error) {
		calls++
		return Outcome{Status: 201, Body: []byte(`{"id":"group-1","version":1}`)}, nil
	}

	first, err := Run(ctx, pool, req, fn)
	if err != nil {
		t.Fatalf("first Run: %v", err)
	}
	if first.Replayed {
		t.Fatal("first Run Replayed = true, want false")
	}
	if first.Status != 201 {
		t.Fatalf("first status = %d, want 201", first.Status)
	}
	if calls != 1 {
		t.Fatalf("handler calls = %d, want 1", calls)
	}
	var payload map[string]any
	if err := json.Unmarshal(first.Body, &payload); err != nil {
		t.Fatalf("first body is not JSON: %v; body=%s", err, first.Body)
	}
	if payload["id"] != "group-1" {
		t.Fatalf("first body = %s, want id group-1", first.Body)
	}

	second, err := Run(ctx, pool, req, fn)
	if err != nil {
		t.Fatalf("second Run: %v", err)
	}
	if !second.Replayed {
		t.Fatal("second Run Replayed = false, want true")
	}
	if calls != 1 {
		t.Fatalf("handler calls after replay = %d, want 1", calls)
	}
	if second.Status != first.Status {
		t.Fatalf("replay status = %d, want %d", second.Status, first.Status)
	}
	if !bytes.Equal(second.Body, first.Body) {
		t.Fatalf("replay body = %s, want exact %s", second.Body, first.Body)
	}

	var expiresSoon bool
	if err := pool.QueryRow(ctx, `SELECT expires_at > now() + interval '23 hours' AND expires_at < now() + interval '25 hours' FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, key).Scan(&expiresSoon); err != nil {
		t.Fatalf("query idempotency expiry: %v", err)
	}
	if !expiresSoon {
		t.Fatal("idempotency key expires_at is not approximately now() + 24h")
	}
}

func TestRunReplayPreservesNoContentStatus(t *testing.T) {
	pool, userID := setupIdempotencyPool(t)
	ctx := context.Background()
	key := idgen.NewUUIDv7().String()
	req := Request{UserID: userID, Key: key, Method: "DELETE", RouteTemplate: "/v1/devices/{installationId}"}
	calls := 0
	fn := func(ctx context.Context, tx pgx.Tx, q *store.Queries) (Outcome, error) {
		calls++
		return Outcome{Status: 204}, nil
	}
	first, err := Run(ctx, pool, req, fn)
	if err != nil {
		t.Fatalf("first Run: %v", err)
	}
	if first.Status != 204 || len(first.Body) != 0 || first.Replayed {
		t.Fatalf("first = %+v, want 204 empty non-replayed", first)
	}
	second, err := Run(ctx, pool, req, fn)
	if err != nil {
		t.Fatalf("second Run: %v", err)
	}
	if second.Status != 204 || len(second.Body) != 0 || !second.Replayed {
		t.Fatalf("second = %+v, want 204 empty replayed", second)
	}
	if calls != 1 {
		t.Fatalf("handler calls = %d, want 1", calls)
	}
}

func TestRunRejectsKeyReuseOnDifferentRouteOrMethod(t *testing.T) {
	pool, userID := setupIdempotencyPool(t)
	ctx := context.Background()
	key := idgen.NewUUIDv7().String()
	calls := 0
	fn := func(ctx context.Context, tx pgx.Tx, q *store.Queries) (Outcome, error) {
		calls++
		return Outcome{Status: 201, Body: []byte(`{"ok":true}`)}, nil
	}
	if _, err := Run(ctx, pool, Request{UserID: userID, Key: key, Method: "POST", RouteTemplate: "/v1/groups"}, fn); err != nil {
		t.Fatalf("initial Run: %v", err)
	}

	for _, tc := range []struct {
		name   string
		method string
		route  string
	}{
		{"different route", "POST", "/v1/expenses"},
		{"different method", "PUT", "/v1/groups"},
	} {
		t.Run(tc.name, func(t *testing.T) {
			_, err := Run(ctx, pool, Request{UserID: userID, Key: key, Method: tc.method, RouteTemplate: tc.route}, fn)
			if err == nil {
				t.Fatal("Run error = nil, want idempotency_key_reused")
			}
			var ae *apperr.Error
			if !errors.As(err, &ae) {
				t.Fatalf("Run error = %T %v, want *apperr.Error", err, err)
			}
			if ae.Code != "idempotency_key_reused" || ae.Status != 422 {
				t.Fatalf("error code/status = %s/%d, want idempotency_key_reused/422", ae.Code, ae.Status)
			}
			if calls != 1 {
				t.Fatalf("handler calls = %d, want 1", calls)
			}
		})
	}
}

func TestRunExpiredKeyTreatedAsAbsentAndReplaced(t *testing.T) {
	pool, userID := setupIdempotencyPool(t)
	ctx := context.Background()
	key := idgen.NewUUIDv7().String()
	calls := 0
	firstFn := func(ctx context.Context, tx pgx.Tx, q *store.Queries) (Outcome, error) {
		calls++
		return Outcome{Status: 201, Body: []byte(`{"result":"old"}`)}, nil
	}
	if _, err := Run(ctx, pool, Request{UserID: userID, Key: key, Method: "POST", RouteTemplate: "/v1/groups"}, firstFn); err != nil {
		t.Fatalf("first Run: %v", err)
	}
	if _, err := pool.Exec(ctx, `UPDATE idempotency_keys SET expires_at = now() - interval '1 minute' WHERE user_id = $1 AND key = $2`, userID, key); err != nil {
		t.Fatalf("expire key: %v", err)
	}

	secondFn := func(ctx context.Context, tx pgx.Tx, q *store.Queries) (Outcome, error) {
		calls++
		return Outcome{Status: 200, Body: []byte(`{"result":"new"}`)}, nil
	}
	// The expired row is treated as absent, so even a different route is
	// accepted and replaces the row with the new result.
	result, err := Run(ctx, pool, Request{UserID: userID, Key: key, Method: "POST", RouteTemplate: "/v1/expenses"}, secondFn)
	if err != nil {
		t.Fatalf("second Run after expiry: %v", err)
	}
	if result.Replayed || result.Status != 200 || calls != 2 {
		t.Fatalf("result = %+v calls=%d, want fresh 200 after 2 calls", result, calls)
	}
	var payload map[string]any
	if err := json.Unmarshal(result.Body, &payload); err != nil || payload["result"] != "new" {
		t.Fatalf("result body = %s, want result=new", result.Body)
	}

	var method, path string
	var status int
	var body []byte
	if err := pool.QueryRow(ctx, `SELECT method, path, status, body FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, key).Scan(&method, &path, &status, &body); err != nil {
		t.Fatalf("query replaced idempotency key: %v", err)
	}
	if method != "POST" || path != "/v1/expenses" || status != 200 || !strings.Contains(string(body), `"new"`) {
		t.Fatalf("replaced row = (%s,%s,%d,%s), want POST /v1/expenses 200 new", method, path, status, body)
	}

	replay, err := Run(ctx, pool, Request{UserID: userID, Key: key, Method: "POST", RouteTemplate: "/v1/expenses"}, secondFn)
	if err != nil {
		t.Fatalf("replay after replacement: %v", err)
	}
	if !replay.Replayed || !bytes.Equal(replay.Body, result.Body) || calls != 2 {
		t.Fatalf("replay = %+v calls=%d, want stored response without re-execution", replay, calls)
	}
}

func TestRunFailedMutationRollsBackAndStoresNothing(t *testing.T) {
	for _, tc := range []struct {
		name    string
		service error
		code    string
		status  int
	}{
		{"conflict 409", apperr.ConflictVersion(2, nil, nil), "conflict_version", 409},
		{"unprocessable 422", apperr.Unprocessable("The request is invalid."), "validation_error", 422},
	} {
		t.Run(tc.name, func(t *testing.T) {
			pool, userID := setupIdempotencyPool(t)
			ctx := context.Background()
			key := idgen.NewUUIDv7().String()
			req := Request{UserID: userID, Key: key, Method: "PATCH", RouteTemplate: "/v1/me"}
			calls := 0
			failFn := func(ctx context.Context, tx pgx.Tx, q *store.Queries) (Outcome, error) {
				calls++
				// Simulate a side effect that must roll back with the failed mutation.
				if _, err := tx.Exec(ctx, `INSERT INTO account_deletion_jobs (user_id) VALUES ($1)`, userID); err != nil {
					return Outcome{}, err
				}
				return Outcome{}, tc.service
			}
			_, err := Run(ctx, pool, req, failFn)
			if err == nil {
				t.Fatal("Run error = nil, want service error")
			}
			var ae *apperr.Error
			if !errors.As(err, &ae) {
				t.Fatalf("Run error = %T %v, want *apperr.Error", err, err)
			}
			if ae.Code != tc.code || ae.Status != tc.status {
				t.Fatalf("error code/status = %s/%d, want %s/%d", ae.Code, ae.Status, tc.code, tc.status)
			}
			if calls != 1 {
				t.Fatalf("handler calls = %d, want 1", calls)
			}
			var keyRows, jobRows int
			if err := pool.QueryRow(ctx, `SELECT count(*) FROM idempotency_keys WHERE user_id = $1 AND key = $2`, userID, key).Scan(&keyRows); err != nil {
				t.Fatalf("count idempotency_keys: %v", err)
			}
			if err := pool.QueryRow(ctx, `SELECT count(*) FROM account_deletion_jobs WHERE user_id = $1`, userID).Scan(&jobRows); err != nil {
				t.Fatalf("count deletion jobs: %v", err)
			}
			if keyRows != 0 || jobRows != 0 {
				t.Fatalf("rows after failed mutation = keys:%d jobs:%d, want 0/0", keyRows, jobRows)
			}

			freshKey := idgen.NewUUIDv7().String()
			freshCalls := 0
			ok, err := Run(ctx, pool, Request{UserID: userID, Key: freshKey, Method: "PATCH", RouteTemplate: "/v1/me"}, func(ctx context.Context, tx pgx.Tx, q *store.Queries) (Outcome, error) {
				freshCalls++
				return Outcome{Status: 200, Body: []byte(`{"ok":true}`)}, nil
			})
			if err != nil {
				t.Fatalf("fresh key Run: %v", err)
			}
			if ok.Status != 200 || ok.Replayed || freshCalls != 1 {
				t.Fatalf("fresh key result = %+v calls=%d, want fresh 200", ok, freshCalls)
			}
		})
	}
}

func TestRunConcurrentIdenticalRequestsExecuteOnce(t *testing.T) {
	pool, userID := setupIdempotencyPool(t)
	ctx, cancel := context.WithTimeout(context.Background(), 15*time.Second)
	defer cancel()
	key := idgen.NewUUIDv7().String()
	req := Request{UserID: userID, Key: key, Method: "POST", RouteTemplate: "/v1/groups"}

	var mu sync.Mutex
	calls := 0
	entered := make(chan struct{})
	release := make(chan struct{})
	fn := func(ctx context.Context, tx pgx.Tx, q *store.Queries) (Outcome, error) {
		mu.Lock()
		calls++
		call := calls
		mu.Unlock()
		if call == 1 {
			close(entered)
			select {
			case <-release:
			case <-ctx.Done():
				return Outcome{}, ctx.Err()
			}
		}
		return Outcome{Status: 201, Body: []byte(`{"id":"concurrent","version":1}`)}, nil
	}

	type runResult struct {
		res Result
		err error
	}
	firstDone := make(chan runResult, 1)
	go func() {
		res, err := Run(ctx, pool, req, fn)
		firstDone <- runResult{res: res, err: err}
	}()

	select {
	case <-entered:
	case <-time.After(5 * time.Second):
		t.Fatal("first handler did not start")
	}

	secondDone := make(chan runResult, 1)
	go func() {
		res, err := Run(ctx, pool, req, fn)
		secondDone <- runResult{res: res, err: err}
	}()

	select {
	case got := <-secondDone:
		t.Fatalf("second concurrent request completed before first committed: res=%+v err=%v", got.res, got.err)
	case <-time.After(250 * time.Millisecond):
	}

	close(release)

	var first, second runResult
	select {
	case first = <-firstDone:
	case <-time.After(5 * time.Second):
		t.Fatal("first request did not finish")
	}
	select {
	case second = <-secondDone:
	case <-time.After(5 * time.Second):
		t.Fatal("second request did not finish")
	}
	if first.err != nil || second.err != nil {
		t.Fatalf("Run errors = first:%v second:%v, want nil", first.err, second.err)
	}
	if first.res.Status != 201 || second.res.Status != 201 {
		t.Fatalf("statuses = %d/%d, want 201/201", first.res.Status, second.res.Status)
	}
	if !bytes.Equal(first.res.Body, second.res.Body) {
		t.Fatalf("bodies differ: first=%s second=%s", first.res.Body, second.res.Body)
	}
	if first.res.Replayed {
		t.Fatal("first request Replayed = true, want false")
	}
	if !second.res.Replayed {
		t.Fatal("second request Replayed = false, want true")
	}
	mu.Lock()
	gotCalls := calls
	mu.Unlock()
	if gotCalls != 1 {
		t.Fatalf("handler calls = %d, want 1", gotCalls)
	}
}

func TestRunValidatesRequest(t *testing.T) {
	pool, userID := setupIdempotencyPool(t)
	ctx := context.Background()
	fn := func(ctx context.Context, tx pgx.Tx, q *store.Queries) (Outcome, error) {
		return Outcome{Status: 200, Body: []byte(`{}`)}, nil
	}
	cases := []struct {
		name string
		req  Request
	}{
		{"non-v7 key", Request{UserID: userID, Key: "550e8400-e29b-41d4-a716-446655440000", Method: "POST", RouteTemplate: "/v1/groups"}},
		{"malformed key", Request{UserID: userID, Key: "not-a-uuid", Method: "POST", RouteTemplate: "/v1/groups"}},
		{"missing method", Request{UserID: userID, Key: idgen.NewUUIDv7().String(), RouteTemplate: "/v1/groups"}},
		{"missing route", Request{UserID: userID, Key: idgen.NewUUIDv7().String(), Method: "POST"}},
		{"missing user", Request{Key: idgen.NewUUIDv7().String(), Method: "POST", RouteTemplate: "/v1/groups"}},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			_, err := Run(ctx, pool, tc.req, fn)
			var ae *apperr.Error
			if !errors.As(err, &ae) || ae.Code != "validation_error" || ae.Status != 400 {
				t.Fatalf("Run error = %v, want 400 validation_error", err)
			}
		})
	}
	if _, err := Run(ctx, nil, Request{UserID: userID, Key: idgen.NewUUIDv7().String(), Method: "POST", RouteTemplate: "/v1/groups"}, fn); err == nil {
		t.Fatal("Run(nil pool) error = nil, want error")
	}
	if _, err := Run(ctx, pool, Request{UserID: userID, Key: idgen.NewUUIDv7().String(), Method: "POST", RouteTemplate: "/v1/groups"}, nil); err == nil {
		t.Fatal("Run(nil handler) error = nil, want error")
	}
}

func TestIdempotencyNilAndValidationEdges(t *testing.T) {
	ctx := context.Background()
	var nilCtx context.Context
	userID := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f")
	key := idgen.NewUUIDv7().String()

	if _, err := Begin(nilCtx, nil, BeginParams{}); err == nil {
		t.Fatal("Begin(nil queries) error = nil")
	}
	if _, err := Finish(nilCtx, nil, FinishParams{}); err == nil {
		t.Fatal("Finish(nil queries) error = nil")
	}
	if _, err := Finish(ctx, store.New(nil), FinishParams{Status: 199}); err == nil {
		t.Fatal("Finish(non-2xx) error = nil")
	}
	if _, err := Finish(ctx, store.New(nil), FinishParams{Status: 200, Body: []byte("{invalid")}); err == nil {
		t.Fatal("Finish(invalid JSON) error = nil")
	}

	pool := testdb.NewPool(t)
	pool.Close()
	closedQ := store.New(pool)
	if _, err := Begin(ctx, closedQ, BeginParams{UserID: userID, Key: key, Method: http.MethodPost, RouteTemplate: "/v1/test"}); err == nil {
		t.Fatal("Begin(closed pool) error = nil")
	}
	if _, err := Finish(ctx, closedQ, FinishParams{UserID: userID, Key: key, Status: http.StatusOK, Body: []byte("{}")}); err == nil {
		t.Fatal("Finish(closed pool) error = nil")
	}

	if _, err := Run(nilCtx, nil, Request{UserID: userID, Key: key, Method: http.MethodPost, RouteTemplate: "/v1/test"}, nil); err == nil {
		t.Fatal("Run(nil pool) error = nil")
	}
	_, err := Run(ctx, nil, Request{UserID: userID, Key: "", Method: http.MethodPost, RouteTemplate: "/v1/test"}, nil)
	var ae *apperr.Error
	if err == nil || !asAppErr(err, &ae) || ae.Code != "validation_error" {
		t.Fatalf("Run(empty key) error = %v, want validation_error", err)
	}

	// A handler returning a non-2xx status fails the mutation and stores nothing.
	livePool := testdb.NewPool(t)
	liveQ := store.New(livePool)
	_ = liveQ
	_, err = Run(ctx, livePool, Request{UserID: userID, Key: key, Method: http.MethodPost, RouteTemplate: "/v1/test"},
		func(context.Context, pgx.Tx, *store.Queries) (Outcome, error) {
			return Outcome{Status: http.StatusInternalServerError}, nil
		})
	if err == nil {
		t.Fatal("Run(non-2xx handler outcome) error = nil")
	}
}

func asAppErr(err error, target **apperr.Error) bool {
	ae, ok := err.(*apperr.Error)
	if ok {
		*target = ae
	}
	return ok
}
