// Package idempotency implements the transaction-scoped idempotency key store
// used by every Teilo mutation. Keys are scoped to (user_id, key), bound to the
// request method and route template, and a successful 2xx response is stored
// for 24 hours and replayed verbatim. Rejected mutations roll back and store
// nothing.
package idempotency

import (
	"context"
	"encoding/json"
	"errors"
	"fmt"
	"net/http"
	"time"

	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/store"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgconn"
	"github.com/jackc/pgx/v5/pgtype"
	"github.com/jackc/pgx/v5/pgxpool"
)

const keyLifetime = 24 * time.Hour

// Request identifies one idempotent mutation attempt.
type Request struct {
	UserID        uuid.UUID
	Key           string
	Method        string
	RouteTemplate string
}

// Outcome is the 2xx response produced by a mutation closure. Body is the
// serialised JSON payload; it is nil/empty for 204 No Content responses.
type Outcome struct {
	Status int
	Body   []byte
}

// Result is the response returned to the caller, either freshly committed or
// replayed from the stored idempotency row.
type Result struct {
	Status   int
	Body     []byte
	Replayed bool
}

// Handler executes the mutation inside the transaction that owns the pending
// idempotency key row.
type Handler func(ctx context.Context, tx pgx.Tx, q *store.Queries) (Outcome, error)

// BeginParams identifies the key row to create or replay.
type BeginParams struct {
	UserID        uuid.UUID
	Key           string
	Method        string
	RouteTemplate string
}

// Stored is a previously committed response for an active key.
type Stored struct {
	Status int
	Body   []byte
}

// FinishParams describes the committed 2xx response to store for a key.
type FinishParams struct {
	UserID uuid.UUID
	Key    string
	Status int
	Body   []byte
}

var errKeyInsertRace = errors.New("idempotency: concurrent key insert")

// Begin runs inside the caller's transaction. It returns a stored response when
// an active key row already exists for the same method and route template,
// returns idempotency_key_reused for a different method/route, and otherwise
// inserts a pending key row whose primary-key lock blocks concurrent identical
// retries until this transaction commits or rolls back. Expired rows (and
// incomplete rows) are treated as absent and replaced.
func Begin(ctx context.Context, q *store.Queries, p BeginParams) (*Stored, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	if q == nil {
		return nil, fmt.Errorf("idempotency: nil queries")
	}
	row, err := q.GetIdempotencyKeyForUpdate(ctx, store.GetIdempotencyKeyForUpdateParams{
		UserID: p.UserID,
		Key:    p.Key,
	})
	switch {
	case errors.Is(err, pgx.ErrNoRows):
		if err := insertPending(ctx, q, p); err != nil {
			return nil, err
		}
		return nil, nil
	case err != nil:
		return nil, fmt.Errorf("idempotency: lock key: %w", err)
	}

	now := time.Now().UTC()
	expired := !row.ExpiresAt.Valid || !row.ExpiresAt.Time.After(now)
	if expired || row.Status == nil {
		if err := q.DeleteIdempotencyKey(ctx, store.DeleteIdempotencyKeyParams{UserID: p.UserID, Key: p.Key}); err != nil {
			return nil, fmt.Errorf("idempotency: delete expired key: %w", err)
		}
		if err := insertPending(ctx, q, p); err != nil {
			return nil, err
		}
		return nil, nil
	}
	if row.Method != p.Method || row.Path != p.RouteTemplate {
		return nil, apperr.IdempotencyKeyReused()
	}
	status := int(*row.Status)
	body := row.Body
	if status == http.StatusNoContent {
		body = nil
	}
	return &Stored{Status: status, Body: body}, nil
}

// Finish stores the committed 2xx status/body and a fresh 24-hour expiry on
// the pending key row, returning the exact stored body bytes so the first
// response and all replays are byte-identical.
func Finish(ctx context.Context, q *store.Queries, p FinishParams) ([]byte, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	if q == nil {
		return nil, fmt.Errorf("idempotency: nil queries")
	}
	if p.Status < 200 || p.Status > 299 {
		return nil, fmt.Errorf("idempotency: only 2xx responses can be stored")
	}
	body := p.Body
	if len(body) == 0 {
		body = []byte("null")
	} else if !json.Valid(body) {
		return nil, fmt.Errorf("idempotency: response body is not valid JSON")
	}
	status := int16(p.Status)
	if err := q.FinishIdempotencyKey(ctx, store.FinishIdempotencyKeyParams{
		Status:    &status,
		Body:      body,
		ExpiresAt: pgtype.Timestamptz{Time: time.Now().UTC().Add(keyLifetime), Valid: true},
		UserID:    p.UserID,
		Key:       p.Key,
	}); err != nil {
		return nil, fmt.Errorf("idempotency: finish key: %w", err)
	}
	row, err := q.GetIdempotencyKey(ctx, store.GetIdempotencyKeyParams{UserID: p.UserID, Key: p.Key})
	if err != nil {
		return nil, fmt.Errorf("idempotency: read stored response: %w", err)
	}
	if p.Status == http.StatusNoContent {
		return nil, nil
	}
	return row.Body, nil
}

// Run executes a mutation with full idempotency semantics. The transaction
// spans the pending key insert/check, the handler closure and the stored
// response update, so a failed mutation rolls back both its side effects and
// the key row. Concurrent identical retries block on the key primary key and
// replay the committed response without re-executing the handler.
func Run(ctx context.Context, pool *pgxpool.Pool, req Request, fn Handler) (Result, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	canonicalKey, err := validateRequest(req)
	if err != nil {
		return Result{}, err
	}
	if pool == nil {
		return Result{}, apperr.Internal()
	}
	if fn == nil {
		return Result{}, fmt.Errorf("idempotency: nil handler")
	}

	params := BeginParams{
		UserID:        req.UserID,
		Key:           canonicalKey,
		Method:        req.Method,
		RouteTemplate: req.RouteTemplate,
	}
	const maxAttempts = 5
	for attempt := 0; attempt < maxAttempts; attempt++ {
		var replay *Stored
		var committed *Result
		err := store.WithTx(ctx, pool, func(tx pgx.Tx, q *store.Queries) error {
			stored, err := Begin(ctx, q, params)
			if err != nil {
				return err
			}
			if stored != nil {
				replay = stored
				return nil
			}
			out, err := fn(ctx, tx, q)
			if err != nil {
				return err
			}
			if out.Status < 200 || out.Status > 299 {
				return fmt.Errorf("idempotency: handler returned non-2xx status %d", out.Status)
			}
			storedBody, err := Finish(ctx, q, FinishParams{
				UserID: req.UserID,
				Key:    canonicalKey,
				Status: out.Status,
				Body:   out.Body,
			})
			if err != nil {
				return err
			}
			committed = &Result{Status: out.Status, Body: storedBody}
			return nil
		})
		if err != nil {
			if errors.Is(err, errKeyInsertRace) {
				// Another concurrent request inserted the key first and
				// committed; retry to observe its committed row and replay.
				continue
			}
			return Result{}, err
		}
		if replay != nil {
			return Result{Status: replay.Status, Body: replay.Body, Replayed: true}, nil
		}
		if committed == nil {
			return Result{}, fmt.Errorf("idempotency: mutation produced no result")
		}
		return *committed, nil
	}
	return Result{}, fmt.Errorf("idempotency: key contention retries exhausted")
}

func validateRequest(req Request) (string, error) {
	if req.UserID == uuid.Nil {
		return "", apperr.Validation("An authenticated user is required.", apperr.FieldError{Field: "user_id", Message: "required"})
	}
	key := req.Key
	if key == "" {
		return "", apperr.Validation("Idempotency-Key header is required.", apperr.FieldError{Field: "Idempotency-Key", Message: "required"})
	}
	parsed, err := idgen.ParseUUIDv7(key)
	if err != nil {
		return "", apperr.Validation("Idempotency-Key must be a UUIDv7.", apperr.FieldError{Field: "Idempotency-Key", Message: "must be a UUIDv7"})
	}
	if req.Method == "" {
		return "", apperr.Validation("The request method is required for idempotency.", apperr.FieldError{Field: "method", Message: "required"})
	}
	if req.RouteTemplate == "" {
		return "", apperr.Validation("The request route is required for idempotency.", apperr.FieldError{Field: "route", Message: "required"})
	}
	return parsed.String(), nil
}

func insertPending(ctx context.Context, q *store.Queries, p BeginParams) error {
	err := q.InsertIdempotencyKey(ctx, store.InsertIdempotencyKeyParams{
		UserID:    p.UserID,
		Key:       p.Key,
		Method:    p.Method,
		Path:      p.RouteTemplate,
		ExpiresAt: pgtype.Timestamptz{Time: time.Now().UTC().Add(keyLifetime), Valid: true},
	})
	if err == nil {
		return nil
	}
	var pgErr *pgconn.PgError
	if errors.As(err, &pgErr) && pgErr.Code == "23505" {
		return errKeyInsertRace
	}
	return fmt.Errorf("idempotency: insert key: %w", err)
}
