package httpapi

import (
	"context"
	"encoding/json"
	"fmt"
	"net/http"
	"strings"

	"github.com/adhupraba/teilo/server/internal/apperr"
	"github.com/adhupraba/teilo/server/internal/idempotency"
	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/adhupraba/teilo/server/internal/store"
	syncpkg "github.com/adhupraba/teilo/server/internal/sync"
	"github.com/google/uuid"
	"github.com/jackc/pgx/v5"
)

// MutationSpec identifies a mutation request for idempotency binding.
type MutationSpec struct {
	Key           string
	Method        string
	RouteTemplate string
}

// MutationOutcome is the 2xx response returned by a typed mutation closure.
// Payload is JSON-serialised for every status other than 204.
type MutationOutcome[T any] struct {
	Status  int
	Payload T
}

// MutationResult is the committed or replayed HTTP response. It implements the
// operation response visitor interfaces used by generated mutation handlers so
// the first response and every replay emit byte-identical stored bodies.
type MutationResult struct {
	Status   int
	Body     []byte
	Replayed bool
}

func (r MutationResult) write(w http.ResponseWriter) error {
	if r.Status < 100 || r.Status > 599 {
		return fmt.Errorf("httpapi: invalid mutation status %d", r.Status)
	}
	if r.Status != http.StatusNoContent && len(r.Body) > 0 {
		w.Header().Set("Content-Type", "application/json")
	}
	w.WriteHeader(r.Status)
	if len(r.Body) > 0 {
		_, err := w.Write(r.Body)
		return err
	}
	return nil
}

// VisitUpdateMeResponse replays or emits a committed PATCH /v1/me response.
func (r MutationResult) VisitUpdateMeResponse(w http.ResponseWriter) error { return r.write(w) }

// VisitDeleteMeResponse replays or emits a committed DELETE /v1/me response.
func (r MutationResult) VisitDeleteMeResponse(w http.ResponseWriter) error { return r.write(w) }

// VisitPutDeviceResponse replays or emits a committed PUT device response.
func (r MutationResult) VisitPutDeviceResponse(w http.ResponseWriter) error { return r.write(w) }

// VisitDeleteDeviceResponse replays or emits a committed DELETE device response.
func (r MutationResult) VisitDeleteDeviceResponse(w http.ResponseWriter) error { return r.write(w) }

// The remaining visitors let future mutation handlers return a MutationResult
// directly without adding per-operation response adapters.

// VisitAcceptInviteResponse replays or emits a POST invite-accept response.
func (r MutationResult) VisitAcceptInviteResponse(w http.ResponseWriter) error {
	return r.write(w)
}

// VisitAddGroupMemberResponse replays or emits a POST group-member response.
func (r MutationResult) VisitAddGroupMemberResponse(w http.ResponseWriter) error {
	return r.write(w)
}

// VisitCreateCommentResponse replays or emits a POST comment response.
func (r MutationResult) VisitCreateCommentResponse(w http.ResponseWriter) error {
	return r.write(w)
}

// VisitCreateExpenseResponse replays or emits a POST expense response.
func (r MutationResult) VisitCreateExpenseResponse(w http.ResponseWriter) error {
	return r.write(w)
}

// VisitCreateGroupResponse replays or emits a POST group response.
func (r MutationResult) VisitCreateGroupResponse(w http.ResponseWriter) error {
	return r.write(w)
}

// VisitCreateInviteResponse replays or emits a POST invite response.
func (r MutationResult) VisitCreateInviteResponse(w http.ResponseWriter) error {
	return r.write(w)
}

// VisitCreateSettlementResponse replays or emits a POST settlement response.
func (r MutationResult) VisitCreateSettlementResponse(w http.ResponseWriter) error {
	return r.write(w)
}

// VisitDeleteCommentResponse replays or emits a DELETE comment response.
func (r MutationResult) VisitDeleteCommentResponse(w http.ResponseWriter) error { return r.write(w) }

// VisitDeleteExpenseResponse replays or emits a DELETE expense response.
func (r MutationResult) VisitDeleteExpenseResponse(w http.ResponseWriter) error { return r.write(w) }

// VisitDeleteGroupResponse replays or emits a DELETE group response.
func (r MutationResult) VisitDeleteGroupResponse(w http.ResponseWriter) error { return r.write(w) }

// VisitDeleteSettlementResponse replays or emits a DELETE settlement response.
func (r MutationResult) VisitDeleteSettlementResponse(w http.ResponseWriter) error {
	return r.write(w)
}

// VisitRemoveGroupMemberResponse replays or emits a DELETE group-member response.
func (r MutationResult) VisitRemoveGroupMemberResponse(w http.ResponseWriter) error {
	return r.write(w)
}

// VisitRevokeInviteResponse replays or emits a DELETE invite response.
func (r MutationResult) VisitRevokeInviteResponse(w http.ResponseWriter) error { return r.write(w) }

// VisitUpdateCommentResponse replays or emits a PATCH comment response.
func (r MutationResult) VisitUpdateCommentResponse(w http.ResponseWriter) error { return r.write(w) }

// VisitUpdateExpenseResponse replays or emits a PATCH expense response.
func (r MutationResult) VisitUpdateExpenseResponse(w http.ResponseWriter) error { return r.write(w) }

// VisitUpdateGroupResponse replays or emits a PATCH group response.
func (r MutationResult) VisitUpdateGroupResponse(w http.ResponseWriter) error { return r.write(w) }

// VisitUpdateMyMembershipResponse replays or emits a PATCH membership response.
func (r MutationResult) VisitUpdateMyMembershipResponse(w http.ResponseWriter) error {
	return r.write(w)
}

// VisitUpdateSettlementResponse replays or emits a PATCH settlement response.
func (r MutationResult) VisitUpdateSettlementResponse(w http.ResponseWriter) error {
	return r.write(w)
}

// Mutation wraps one typed mutation closure in the idempotency and transaction
// boundary. It validates the Idempotency-Key header, binds the request to the
// authenticated user, method and route template, executes the closure and the
// stored-response update in one transaction, collects committed sync events,
// and invokes Hooks.OnCommit only after a fresh commit (never on replay). The
// returned error maps directly to a Problem response through ProblemFromError.
func Mutation[T any](
	ctx context.Context,
	s *Server,
	spec MutationSpec,
	fn func(ctx context.Context, tx pgx.Tx, q *store.Queries) (MutationOutcome[T], error),
) (MutationResult, error) {
	if ctx == nil {
		ctx = context.Background()
	}
	if s == nil {
		return MutationResult{}, apperr.Internal()
	}
	key := strings.TrimSpace(spec.Key)
	if key == "" {
		return MutationResult{}, apperr.Validation("Idempotency-Key header is required.",
			apperr.FieldError{Field: "Idempotency-Key", Message: "required"})
	}
	parsedKey, err := idgen.ParseUUIDv7(key)
	if err != nil {
		return MutationResult{}, apperr.Validation("Idempotency-Key must be a UUIDv7.",
			apperr.FieldError{Field: "Idempotency-Key", Message: "must be a UUIDv7"})
	}
	principal, ok := PrincipalFromContext(ctx)
	if !ok || principal.UserID == uuid.Nil {
		return MutationResult{}, apperr.Unauthorized()
	}
	if s.pool == nil {
		return MutationResult{}, apperr.Internal()
	}
	if fn == nil {
		return MutationResult{}, apperr.Internal()
	}

	collector := &syncpkg.CommitEvents{}
	runCtx := syncpkg.WithCommitCollector(ctx, collector)
	result, err := idempotency.Run(runCtx, s.pool, idempotency.Request{
		UserID:        principal.UserID,
		Key:           parsedKey.String(),
		Method:        spec.Method,
		RouteTemplate: spec.RouteTemplate,
	}, func(innerCtx context.Context, tx pgx.Tx, q *store.Queries) (idempotency.Outcome, error) {
		out, err := fn(innerCtx, tx, q)
		if err != nil {
			return idempotency.Outcome{}, err
		}
		if out.Status < http.StatusOK || out.Status > 299 {
			return idempotency.Outcome{}, fmt.Errorf("httpapi: mutation returned non-2xx status %d", out.Status)
		}
		if out.Status == http.StatusNoContent {
			return idempotency.Outcome{Status: out.Status}, nil
		}
		body, err := json.Marshal(out.Payload)
		if err != nil {
			return idempotency.Outcome{}, fmt.Errorf("httpapi: marshal mutation response: %w", err)
		}
		return idempotency.Outcome{Status: out.Status, Body: body}, nil
	})
	if err != nil {
		return MutationResult{}, err
	}
	if !result.Replayed {
		events := collector.Events()
		if len(events) > 0 {
			commitEvents := make([]CommitEvent, 0, len(events))
			for _, ev := range events {
				commitEvents = append(commitEvents, CommitEvent{Seq: ev.Seq, GroupID: ev.GroupID})
			}
			s.notifyCommit(ctx, commitEvents)
		}
	}
	return MutationResult{Status: result.Status, Body: result.Body, Replayed: result.Replayed}, nil
}
