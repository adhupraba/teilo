// Package apperr defines the typed application errors used by Teilo services
// and their safe mapping to HTTP problem responses.
package apperr

import (
	"fmt"

	"github.com/google/uuid"
)

// FieldError is a generic field-level validation message. Field names and
// messages must never embed request values or private data.
type FieldError struct {
	Field   string `json:"field"`
	Message string `json:"message"`
}

// Error is a typed application error with a stable machine-readable code.
// Detail and FieldErrors are always generic and must never contain PII,
// tokens, descriptions, notes, comments or amounts.
type Error struct {
	Code           string
	Status         int
	Detail         string
	FieldErrors    []FieldError
	CurrentVersion *int
	CurrentDeleted *bool
	ActorID        *uuid.UUID
}

// Error returns a safe string containing only the stable code and status.
// It deliberately omits Detail so callers cannot accidentally leak private
// data through error wrapping or logging.
func (e *Error) Error() string {
	if e == nil {
		return "apperr: nil"
	}
	return fmt.Sprintf("%s (status %d)", e.Code, e.Status)
}

// New constructs an application error with an explicit code and status.
func New(code string, status int, detail string) *Error {
	return &Error{Code: code, Status: status, Detail: detail}
}

// Validation returns a 400 validation_error.
func Validation(detail string, fields ...FieldError) *Error {
	return &Error{Code: "validation_error", Status: 400, Detail: detail, FieldErrors: fields}
}

// BadRequest is an alias for Validation for callers that prefer the HTTP name.
func BadRequest(detail string) *Error {
	return Validation(detail)
}

// Unprocessable returns a 422 validation_error for semantic rejections.
func Unprocessable(detail string, fields ...FieldError) *Error {
	return &Error{Code: "validation_error", Status: 422, Detail: detail, FieldErrors: fields}
}

// Unauthorized returns a 401 unauthorized.
func Unauthorized() *Error {
	return &Error{Code: "unauthorized", Status: 401, Detail: "Authentication is required."}
}

// Forbidden returns a 403 forbidden.
func Forbidden(detail string) *Error {
	if detail == "" {
		detail = "You do not have permission to perform this action."
	}
	return &Error{Code: "forbidden", Status: 403, Detail: detail}
}

// NotFound returns a 404 not_found.
func NotFound(detail string) *Error {
	if detail == "" {
		detail = "The requested resource was not found."
	}
	return &Error{Code: "not_found", Status: 404, Detail: detail}
}

// NotMember returns a 404 not_member without revealing whether the resource exists.
func NotMember() *Error {
	return &Error{Code: "not_member", Status: 404, Detail: "The requested resource was not found."}
}

// AlreadyExists returns a 409 already_exists.
func AlreadyExists(detail string) *Error {
	if detail == "" {
		detail = "The resource already exists."
	}
	return &Error{Code: "already_exists", Status: 409, Detail: detail}
}

// ConflictVersion returns a 409 conflict_version with only generic conflict
// metadata; entity data is never included.
func ConflictVersion(currentVersion int, currentDeleted *bool, actorID *uuid.UUID) *Error {
	e := &Error{
		Code:           "conflict_version",
		Status:         409,
		Detail:         "The entity was changed by another request.",
		CurrentVersion: &currentVersion,
	}
	if currentDeleted != nil {
		v := *currentDeleted
		e.CurrentDeleted = &v
	}
	if actorID != nil {
		id := *actorID
		e.ActorID = &id
	}
	return e
}

// GroupCurrencyLocked returns a 422 group_currency_locked.
func GroupCurrencyLocked() *Error {
	return &Error{Code: "group_currency_locked", Status: 422, Detail: "The group currency cannot be changed after expenses or settlements exist."}
}

// GroupNotEmpty returns a 409 group_not_empty.
func GroupNotEmpty() *Error {
	return &Error{Code: "group_not_empty", Status: 409, Detail: "The group still has expenses or settlements."}
}

// BalanceNotZero returns a 409 balance_not_zero.
func BalanceNotZero() *Error {
	return &Error{Code: "balance_not_zero", Status: 409, Detail: "The member has a non-zero balance in this group."}
}

// MemberLimitReached returns a 409 member_limit_reached.
func MemberLimitReached() *Error {
	return &Error{Code: "member_limit_reached", Status: 409, Detail: "The group has reached its member limit."}
}

// AllocationMismatch returns a 422 allocation_mismatch.
func AllocationMismatch() *Error {
	return &Error{Code: "allocation_mismatch", Status: 422, Detail: "The declared split amounts do not match the split inputs."}
}

// InviteExpired returns a 410 invite_expired.
func InviteExpired() *Error {
	return &Error{Code: "invite_expired", Status: 410, Detail: "The invite has expired or was revoked."}
}

// InviteExhausted returns a 410 invite_exhausted.
func InviteExhausted() *Error {
	return &Error{Code: "invite_exhausted", Status: 410, Detail: "The invite has no uses remaining."}
}

// IdempotencyKeyReused returns a 422 idempotency_key_reused.
func IdempotencyKeyReused() *Error {
	return &Error{Code: "idempotency_key_reused", Status: 422, Detail: "The idempotency key was already used for a different request."}
}

// CursorExpired returns a 410 cursor_expired.
func CursorExpired() *Error {
	return &Error{Code: "cursor_expired", Status: 410, Detail: "The sync cursor is older than the retained change history."}
}

// RateLimited returns a 429 rate_limited.
func RateLimited() *Error {
	return &Error{Code: "rate_limited", Status: 429, Detail: "Too many requests."}
}

// PayloadTooLarge returns a 413 payload_too_large.
func PayloadTooLarge() *Error {
	return &Error{Code: "payload_too_large", Status: 413, Detail: "The request body exceeds the 1 MiB limit."}
}

// Internal returns a 500 internal_error with a generic detail.
func Internal() *Error {
	return &Error{Code: "internal_error", Status: 500, Detail: "An internal error occurred."}
}

// NotImplemented returns a 501 not_implemented.
func NotImplemented() *Error {
	return &Error{Code: "not_implemented", Status: 501, Detail: "This operation is not implemented."}
}

// ServiceUnavailable returns a 503 service_unavailable.
func ServiceUnavailable() *Error {
	return &Error{Code: "service_unavailable", Status: 503, Detail: "The service is not ready to accept traffic."}
}
