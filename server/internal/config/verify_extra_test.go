package config

import "testing"

func TestConfigValidationErrorEdges(t *testing.T) {
	if err := validateURL("TEILO_PUBLIC_URL", "/relative-only"); err == nil {
		t.Fatal("validateURL(relative) error = nil")
	}
	clearTeiloEnv(t)
	t.Setenv("TEILO_RATE_LIMIT_DEFAULT", "not-an-integer")
	if _, err := Load(); err == nil {
		t.Fatal("Load(invalid env integer) error = nil")
	}
}
