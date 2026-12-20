package obs

import (
	"log/slog"
	"regexp"
	"strconv"
	"strings"
	"unicode"

	"go.opentelemetry.io/otel/attribute"
)

// attrValidators is the allowlist of structured-log and span attribute keys.
// Only keys listed here can ever be emitted; every value is validated against
// a bounded format or enum so secrets, free-form text and raw paths cannot
// pass through an allowed key.
var attrValidators = map[string]func(string) bool{
	"route":       validRoute,
	"method":      validMethod,
	"status":      validStatus,
	"user_id":     validUUID,
	"group_id":    validUUID,
	"entity_id":   validUUID,
	"request_id":  validUUID,
	"entity_type": validEntityType,
	"error_code":  validErrorCode,
	"provider":    validProvider,
	"attempt":     validAttempt,
	"worker_job":  validWorkerJob,
	"seq":         validSeq,
	"duration_ms": validDurationMS,
}

var (
	uuidRe        = regexp.MustCompile(`^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$`)
	routeLiteral  = regexp.MustCompile(`^[a-z0-9][a-z0-9._-]*$`)
	routeParam    = regexp.MustCompile(`^\{[a-zA-Z][a-zA-Z0-9_]*\}$`)
	routeUUIDRe   = regexp.MustCompile(`^[0-9a-fA-F]{8}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{4}-[0-9a-fA-F]{12}$`)
	digitsRe      = regexp.MustCompile(`^[0-9]+$`)
	secretTokenRe = regexp.MustCompile(`(?i)(bearer\s|eyJ[a-zA-Z0-9_-]{8,}|^[A-Za-z0-9_-]{32,}$)`)
)

var (
	methods = enumSet("GET", "POST", "PUT", "PATCH", "DELETE", "HEAD", "OPTIONS")

	entityTypes = enumSet(
		"group", "group_member", "expense", "settlement", "comment", "member",
		"invite", "profile", "device", "activity", "user", "notification",
		"change",
	)

	errorCodes = enumSet(
		"validation_error", "unauthorized", "forbidden", "not_found", "not_member",
		"conflict_version", "group_currency_locked", "group_not_empty",
		"balance_not_zero", "member_limit_reached", "allocation_mismatch",
		"already_exists", "invite_expired", "invite_exhausted",
		"idempotency_key_reused", "cursor_expired", "rate_limited",
		"payload_too_large", "internal_error", "not_implemented", "push_disabled",
		"bad_request",
	)

	providers = enumSet("fcm", "firebase", "supabase", "auth", "admin", "postgres", "otlp")

	workerJobs = enumSet(
		"notification_outbox", "outbox", "push", "deletion", "retention",
		"maintenance", "sweep",
	)

	rateLimitBuckets = enumSet(
		"default", "mutations", "invite_accept", "config", "public",
	)
)

func enumSet(values ...string) map[string]struct{} {
	set := make(map[string]struct{}, len(values))
	for _, value := range values {
		set[value] = struct{}{}
	}
	return set
}

func inEnum(set map[string]struct{}, value string) bool {
	_, ok := set[value]
	return ok
}

// Attr returns a slog attribute only when the key is allowlisted and the
// value passes that key's bounded validation. Disallowed keys collapse to a
// generic redacted marker; disallowed values are replaced with "redacted"
// under the original key so neither secret values nor untrusted keys escape.
func Attr(key, value string) slog.Attr {
	validator, ok := attrValidators[key]
	if !ok {
		return slog.String("redacted", "redacted")
	}
	if !validAttrValue(value) || !validator(value) {
		return slog.String(key, "redacted")
	}
	return slog.String(key, value)
}

// SpanAttr validates key and value through the same allowlist as log
// attributes and returns an OpenTelemetry attribute. The boolean is false when
// the key or value is rejected, so callers never emit unvalidated span data.
func SpanAttr(key, value string) (attribute.KeyValue, bool) {
	attr := Attr(key, value)
	if attr.Key != key || attr.Value.Kind() != slog.KindString {
		return attribute.KeyValue{}, false
	}
	if attr.Value.String() == "redacted" {
		return attribute.KeyValue{}, false
	}
	return attribute.String(key, attr.Value.String()), true
}

func validAttrValue(value string) bool {
	if value == "" || len(value) > 256 {
		return false
	}
	for _, r := range value {
		if unicode.IsControl(r) {
			return false
		}
	}
	if !uuidRe.MatchString(value) && secretTokenRe.MatchString(value) {
		return false
	}
	return true
}

func validUUID(value string) bool {
	return uuidRe.MatchString(value)
}

func validMethod(value string) bool {
	return inEnum(methods, value)
}

func validStatus(value string) bool {
	if len(value) != 3 || !digitsRe.MatchString(value) {
		return false
	}
	code, err := strconv.Atoi(value)
	return err == nil && code >= 100 && code <= 599
}

func validEntityType(value string) bool {
	return inEnum(entityTypes, value)
}

func validErrorCode(value string) bool {
	return inEnum(errorCodes, value)
}

func validProvider(value string) bool {
	return inEnum(providers, value)
}

func validWorkerJob(value string) bool {
	return inEnum(workerJobs, value)
}

func validAttempt(value string) bool {
	if len(value) > 3 || !digitsRe.MatchString(value) {
		return false
	}
	n, err := strconv.Atoi(value)
	return err == nil && n >= 0 && n <= 100
}

func validSeq(value string) bool {
	if len(value) > 19 || !digitsRe.MatchString(value) {
		return false
	}
	_, err := strconv.ParseInt(value, 10, 64)
	return err == nil
}

func validDurationMS(value string) bool {
	if len(value) > 12 || !digitsRe.MatchString(value) {
		return false
	}
	_, err := strconv.ParseInt(value, 10, 64)
	return err == nil
}

// validRoute accepts only path templates: static route words and "{param}"
// placeholders. Concrete IDs, query strings, secret-looking route parameters
// and raw `/join/<token>` or `/v1/invites/<token>` paths are rejected.
func validRoute(route string) bool {
	if route == "" || len(route) > 128 || !strings.HasPrefix(route, "/") {
		return false
	}
	if strings.ContainsAny(route, "?#%\\ \"'<>@:") {
		return false
	}
	segments := strings.Split(route[1:], "/")
	for i, segment := range segments {
		if segment == "" {
			return false
		}
		if routeParam.MatchString(segment) {
			continue
		}
		if !routeLiteral.MatchString(segment) {
			return false
		}
		if routeUUIDRe.MatchString(segment) || digitsRe.MatchString(segment) || len(segment) > 32 {
			return false
		}
		// Routes whose segment is a secret must only ever appear as templates.
		if i == 1 && segments[0] == "join" {
			return false
		}
		if i == 2 && len(segments) > 1 && segments[0] == "v1" && segments[1] == "invites" {
			return false
		}
	}
	return true
}

// RouteLabel converts a route template into a bounded Prometheus label value.
// Invalid, raw or unknown routes collapse to "/unknown" so labels stay finite.
func RouteLabel(route string) string {
	if !validRoute(route) {
		return "/unknown"
	}
	return route
}

// MethodLabel converts an HTTP method into a bounded Prometheus label value.
func MethodLabel(method string) string {
	if !validMethod(method) {
		return "OTHER"
	}
	return method
}

// StatusLabel converts an HTTP status code into a bounded label value.
func StatusLabel(status int) string {
	if status < 100 || status > 599 {
		return "unknown"
	}
	return strconv.Itoa(status)
}

// RateLimitBucketLabel converts a rate-limit bucket name into a bounded label.
func RateLimitBucketLabel(bucket string) string {
	if !inEnum(rateLimitBuckets, bucket) {
		return "other"
	}
	return bucket
}

// DBPoolStateLabel converts a DB pool state name into a bounded label.
func DBPoolStateLabel(state string) string {
	switch state {
	case "acquired", "idle", "total", "max", "constructing", "empty", "canceled":
		return state
	default:
		return "other"
	}
}
