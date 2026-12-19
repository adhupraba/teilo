package idgen_test

import (
	"testing"

	"github.com/adhupraba/teilo/server/internal/idgen"
)

func TestParseUUIDv7RejectsMalformedCanonicalUUID(t *testing.T) {
	if _, err := idgen.ParseUUIDv7("zzzzzzzz-zzzz-zzzz-zzzz-zzzzzzzzzzzz"); err == nil {
		t.Fatal("ParseUUIDv7(malformed UUID) error = nil")
	}
}
