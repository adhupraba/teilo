// Package idgen generates and validates UUID version 7 identifiers used by
// the Teilo server.
package idgen

import (
	"errors"
	"fmt"

	"github.com/google/uuid"
)

// ErrInvalidUUIDv7 is returned when a string is not a canonical UUIDv7.
var ErrInvalidUUIDv7 = errors.New("invalid uuidv7")

// NewUUIDv7 returns a new time-ordered UUID version 7.
func NewUUIDv7() uuid.UUID {
	return uuid.Must(uuid.NewV7())
}

// ParseUUIDv7 parses s and requires it to be a canonical (36-character,
// hyphenated) UUID version 7 string.
func ParseUUIDv7(s string) (uuid.UUID, error) {
	if len(s) != 36 {
		return uuid.Nil, fmt.Errorf("%w: length must be 36", ErrInvalidUUIDv7)
	}
	id, err := uuid.Parse(s)
	if err != nil {
		return uuid.Nil, fmt.Errorf("%w: %v", ErrInvalidUUIDv7, err)
	}
	if id.Version() != 7 {
		return uuid.Nil, fmt.Errorf("%w: version must be 7", ErrInvalidUUIDv7)
	}
	return id, nil
}
