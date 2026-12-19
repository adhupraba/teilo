package apperr

import (
	"errors"
	"fmt"
	"strings"
	"testing"

	"github.com/google/uuid"
)

func TestErrorStringIsSafeAndOmitsDetail(t *testing.T) {
	secret := "alice@example.com Dinner at Time Out Market 4500"
	e := Validation(secret)
	if got := e.Error(); strings.Contains(got, secret) || strings.Contains(got, "alice") || strings.Contains(got, "4500") {
		t.Fatalf("Error() = %q, leaked detail", got)
	}
	if !strings.Contains(e.Error(), "validation_error") || !strings.Contains(e.Error(), "400") {
		t.Fatalf("Error() = %q, want code and status", e.Error())
	}
	var nilErr *Error
	if got := nilErr.Error(); got == "" {
		t.Fatal("nil Error() returned empty string")
	}
	e2 := Validation("generic detail", FieldError{Field: "name", Message: "required"})
	if len(e2.FieldErrors) != 1 || e2.FieldErrors[0].Field != "name" || e2.Status != 400 {
		t.Fatalf("Validation fields = %+v", e2)
	}
}

func TestConstructors(t *testing.T) {
	actor := uuid.MustParse("0190f5e0-7a3b-7c4d-8e5f-6a7b8c9d0e1f")
	deleted := true
	cv := ConflictVersion(3, &deleted, &actor)
	if cv.Code != "conflict_version" || cv.Status != 409 || cv.CurrentVersion == nil || *cv.CurrentVersion != 3 || cv.CurrentDeleted == nil || !*cv.CurrentDeleted || cv.ActorID == nil || *cv.ActorID != actor {
		t.Fatalf("ConflictVersion() = %+v", cv)
	}
	cases := []struct {
		err    *Error
		code   string
		status int
	}{
		{BadRequest("bad"), "validation_error", 400},
		{Unprocessable("bad"), "validation_error", 422},
		{Unauthorized(), "unauthorized", 401},
		{Forbidden(""), "forbidden", 403},
		{NotFound(""), "not_found", 404},
		{NotMember(), "not_member", 404},
		{AlreadyExists(""), "already_exists", 409},
		{GroupCurrencyLocked(), "group_currency_locked", 422},
		{GroupNotEmpty(), "group_not_empty", 409},
		{BalanceNotZero(), "balance_not_zero", 409},
		{MemberLimitReached(), "member_limit_reached", 409},
		{AllocationMismatch(), "allocation_mismatch", 422},
		{InviteExpired(), "invite_expired", 410},
		{InviteExhausted(), "invite_exhausted", 410},
		{IdempotencyKeyReused(), "idempotency_key_reused", 422},
		{CursorExpired(), "cursor_expired", 410},
		{RateLimited(), "rate_limited", 429},
		{PayloadTooLarge(), "payload_too_large", 413},
		{Internal(), "internal_error", 500},
		{NotImplemented(), "not_implemented", 501},
		{ServiceUnavailable(), "service_unavailable", 503},
	}
	for _, tc := range cases {
		if tc.err.Code != tc.code || tc.err.Status != tc.status {
			t.Errorf("constructor = %s/%d, want %s/%d", tc.err.Code, tc.err.Status, tc.code, tc.status)
		}
		if tc.err.Detail == "" {
			t.Errorf("%s detail is empty", tc.code)
		}
	}
	var target *Error
	wrapped := fmt.Errorf("wrap: %w", BadRequest("generic"))
	if !errors.As(wrapped, &target) || target.Code != "validation_error" {
		t.Fatalf("errors.As failed on wrapped error: %v", wrapped)
	}
}

func TestNewExplicitError(t *testing.T) {
	err := New("custom_code", 418, "generic detail")
	if err.Code != "custom_code" || err.Status != 418 || err.Detail != "generic detail" {
		t.Fatalf("New() = %+v", err)
	}
}
