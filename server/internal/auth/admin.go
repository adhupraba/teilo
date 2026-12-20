package auth

import (
	"context"
	"fmt"
	"io"
	"net/http"
	"strconv"
	"strings"
	"time"

	"github.com/adhupraba/teilo/server/internal/obs"
	"github.com/google/uuid"
	"go.opentelemetry.io/otel"
	"go.opentelemetry.io/otel/codes"
	"go.opentelemetry.io/otel/propagation"
	"go.opentelemetry.io/otel/trace"
)

const defaultAdminHTTPTimeout = 10 * time.Second

// AdminHTTPError reports a non-2xx, non-404 response from the Supabase Admin
// API. It carries only the status code and never the secret key.
type AdminHTTPError struct {
	Status int
}

func (e *AdminHTTPError) Error() string {
	return fmt.Sprintf("supabase admin request failed with status %d", e.Status)
}

// AdminClient calls the Supabase Admin API with the server-side secret key.
type AdminClient struct {
	supabaseURL string
	secretKey   string
	client      *http.Client
}

// NewAdminClient constructs a Supabase Admin client. A trailing slash on
// supabaseURL is ignored; client defaults to a bounded-timeout HTTP client.
func NewAdminClient(supabaseURL, secretKey string, client *http.Client) *AdminClient {
	if client == nil {
		client = &http.Client{Timeout: defaultAdminHTTPTimeout}
	}
	return &AdminClient{
		supabaseURL: strings.TrimRight(strings.TrimSpace(supabaseURL), "/"),
		secretKey:   secretKey,
		client:      client,
	}
}

// DeleteUser deletes the Supabase identity for userID. A 2xx or 404 response
// is success; any other status returns *AdminHTTPError. Transport failures
// return a wrapped error. Neither ever contains the secret key.
func (c *AdminClient) DeleteUser(ctx context.Context, userID uuid.UUID) error {
	if c == nil {
		return fmt.Errorf("supabase admin client is nil")
	}
	if ctx == nil {
		ctx = context.Background()
	}
	tracer := otel.Tracer("github.com/adhupraba/teilo/server/internal/auth")
	ctx, span := tracer.Start(ctx, "admin.delete_user", trace.WithSpanKind(trace.SpanKindClient))
	defer span.End()
	setAttr := func(key, value string) {
		if attr, ok := obs.SpanAttr(key, value); ok {
			span.SetAttributes(attr)
		}
	}
	setAttr("provider", "admin")
	setAttr("method", http.MethodDelete)
	setAttr("user_id", userID.String())

	endpoint := c.supabaseURL + "/auth/v1/admin/users/" + userID.String()
	req, err := http.NewRequestWithContext(ctx, http.MethodDelete, endpoint, nil)
	if err != nil {
		span.SetStatus(codes.Error, "")
		setAttr("error_code", "internal_error")
		return c.safeError("build supabase admin delete request", err)
	}
	req.Header.Set("apikey", c.secretKey)
	req.Header.Set("Authorization", "Bearer "+c.secretKey)
	// Propagate W3C trace context to the Supabase Admin API without recording
	// the secret key, URL or response body on the span.
	otel.GetTextMapPropagator().Inject(ctx, propagation.HeaderCarrier(req.Header))

	resp, err := c.client.Do(req)
	if err != nil {
		span.SetStatus(codes.Error, "")
		setAttr("error_code", "internal_error")
		return c.safeError("supabase admin delete user", err)
	}
	defer func() { _ = resp.Body.Close() }()
	_, _ = io.Copy(io.Discard, io.LimitReader(resp.Body, 4096))
	setAttr("status", strconv.Itoa(resp.StatusCode))

	if resp.StatusCode >= http.StatusOK && resp.StatusCode < http.StatusMultipleChoices {
		return nil
	}
	if resp.StatusCode == http.StatusNotFound {
		return nil
	}
	span.SetStatus(codes.Error, "")
	return &AdminHTTPError{Status: resp.StatusCode}
}

// safeError wraps err unless its text contains the secret key, in which case
// a generic error is returned so a misbehaving transport can never leak it.
func (c *AdminClient) safeError(prefix string, err error) error {
	if c.secretKey != "" && strings.Contains(err.Error(), c.secretKey) {
		return fmt.Errorf("%s: transport error", prefix)
	}
	return fmt.Errorf("%s: %w", prefix, err)
}
