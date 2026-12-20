package idgen_test

import (
	"strings"
	"testing"

	"github.com/adhupraba/teilo/server/internal/idgen"
	"github.com/google/uuid"
)

func TestNewUUIDv7VersionAndVariant(t *testing.T) {
	seen := make(map[uuid.UUID]struct{}, 100)
	for range 100 {
		id := idgen.NewUUIDv7()
		if got := id.Version(); got != 7 {
			t.Fatalf("NewUUIDv7 version = %d, want 7", got)
		}
		if got := id.Variant(); got != uuid.RFC4122 {
			t.Fatalf("NewUUIDv7 variant = %v, want RFC4122", got)
		}
		if _, dup := seen[id]; dup {
			t.Fatalf("NewUUIDv7 returned duplicate id %s", id)
		}
		seen[id] = struct{}{}
	}
}

func TestParseUUIDv7AcceptsValid(t *testing.T) {
	want := idgen.NewUUIDv7()
	got, err := idgen.ParseUUIDv7(want.String())
	if err != nil {
		t.Fatalf("ParseUUIDv7(%q) error = %v", want, err)
	}
	if got != want {
		t.Fatalf("ParseUUIDv7 = %s, want %s", got, want)
	}
}

func TestParseUUIDv7RejectsInvalid(t *testing.T) {
	v4 := uuid.New()
	// A version 7 UUID encoded without hyphens (32 hex chars) has the right
	// version nibble but the wrong textual length for our API contract.
	v7NoHyphens := strings.ReplaceAll(idgen.NewUUIDv7().String(), "-", "")
	// A version 7 UUID wrapped in URN form is valid for uuid.Parse but the
	// wrong length for our API contract.
	v7URN := "urn:uuid:" + idgen.NewUUIDv7().String()

	cases := []struct {
		name string
		in   string
	}{
		{name: "empty", in: ""},
		{name: "short", in: "018f0c1e-4f5a-7b6c-8d9e-0f1a2b3c4d5"},
		{name: "long", in: "018f0c1e-4f5a-7b6c-8d9e-0f1a2b3c4d5e0"},
		{name: "non-uuid", in: "not-a-uuid-at-all-but-36-characters-long"},
		{name: "version4", in: v4.String()},
		{name: "no-hyphens", in: v7NoHyphens},
		{name: "urn", in: v7URN},
		{name: "nil", in: uuid.Nil.String()},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			if _, err := idgen.ParseUUIDv7(tc.in); err == nil {
				t.Fatalf("ParseUUIDv7(%q) succeeded, want error", tc.in)
			}
		})
	}
}

func TestParseUUIDv7RejectsMalformedCanonicalUUID(t *testing.T) {
	if _, err := idgen.ParseUUIDv7("zzzzzzzz-zzzz-zzzz-zzzz-zzzzzzzzzzzz"); err == nil {
		t.Fatal("ParseUUIDv7(malformed UUID) error = nil")
	}
}
