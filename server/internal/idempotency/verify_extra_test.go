package idempotency

import (
	"context"
	"net/http"
	"testing"

	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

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
