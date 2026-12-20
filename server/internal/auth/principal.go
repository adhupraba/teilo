// Package auth verifies Supabase-issued JWTs against a cached JWKS and
// provides the server-side Supabase Admin client used for identity deletion.
package auth

import (
	"errors"
	"fmt"
	"strings"

	"github.com/google/uuid"
	"github.com/lestrrat-go/jwx/v3/jwt"
)

// ErrUnauthorized is returned for every authentication failure. Callers map
// any error matching ErrUnauthorized to HTTP 401 without inspecting details.
var ErrUnauthorized = errors.New("unauthorized")

// Principal identifies the authenticated caller of an API request.
type Principal struct {
	UserID      uuid.UUID
	Email       string
	DisplayName string
	Locale      string
	Role        string
}

// Claims are the verified JWT claims normalised into the fields Teilo uses.
type Claims struct {
	UserID      uuid.UUID
	Email       string
	DisplayName string
	Locale      string
	Role        string
}

// ClaimsFromToken validates the identity-bearing claims of a parsed JWT and
// extracts Teilo's normalised Claims. Missing or malformed subjects and
// anonymous-role tokens are rejected with ErrUnauthorized.
func ClaimsFromToken(tok jwt.Token) (Claims, error) {
	if tok == nil {
		return Claims{}, fmt.Errorf("%w: missing token", ErrUnauthorized)
	}

	sub, ok := tok.Subject()
	if !ok || strings.TrimSpace(sub) == "" {
		return Claims{}, fmt.Errorf("%w: missing subject", ErrUnauthorized)
	}
	userID, err := uuid.Parse(sub)
	if err != nil {
		return Claims{}, fmt.Errorf("%w: invalid subject", ErrUnauthorized)
	}

	role := claimString(tok, "role")
	if strings.EqualFold(strings.TrimSpace(role), "anon") {
		return Claims{}, fmt.Errorf("%w: anonymous role", ErrUnauthorized)
	}

	email := claimString(tok, "email")
	metadata := claimMetadata(tok)
	displayName := firstNonEmpty(
		metadataString(metadata, "display_name"),
		metadataString(metadata, "full_name"),
		metadataString(metadata, "name"),
	)
	if displayName == "" {
		displayName = emailLocalPart(email)
	}
	locale := metadataString(metadata, "locale")
	if locale == "" {
		locale = "en"
	}

	return Claims{
		UserID:      userID,
		Email:       email,
		DisplayName: displayName,
		Locale:      locale,
		Role:        role,
	}, nil
}

func claimString(tok jwt.Token, name string) string {
	var value string
	if err := tok.Get(name, &value); err != nil {
		return ""
	}
	return strings.TrimSpace(value)
}

func claimMetadata(tok jwt.Token) map[string]any {
	var metadata map[string]any
	if err := tok.Get("user_metadata", &metadata); err != nil {
		return nil
	}
	return metadata
}

func metadataString(metadata map[string]any, name string) string {
	if metadata == nil {
		return ""
	}
	value, ok := metadata[name]
	if !ok {
		return ""
	}
	s, ok := value.(string)
	if !ok {
		return ""
	}
	return strings.TrimSpace(s)
}

func firstNonEmpty(values ...string) string {
	for _, value := range values {
		if value != "" {
			return value
		}
	}
	return ""
}

func emailLocalPart(email string) string {
	email = strings.TrimSpace(email)
	if email == "" {
		return ""
	}
	at := strings.Index(email, "@")
	if at <= 0 {
		return email
	}
	return email[:at]
}
