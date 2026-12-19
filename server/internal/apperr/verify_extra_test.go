package apperr

import "testing"

func TestNewExplicitError(t *testing.T) {
	err := New("custom_code", 418, "generic detail")
	if err.Code != "custom_code" || err.Status != 418 || err.Detail != "generic detail" {
		t.Fatalf("New() = %+v", err)
	}
}
