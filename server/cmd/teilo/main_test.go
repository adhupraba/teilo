package main

import (
	"bytes"
	"context"
	"errors"
	"strings"
	"testing"

	"github.com/adhupraba/teilo/server/internal/config"
)

func TestRunVersionPrintsVersion(t *testing.T) {
	previous := version
	version = "9.9.9-test"
	t.Cleanup(func() { version = previous })

	var out bytes.Buffer
	err := run(
		context.Background(),
		[]string{"version"},
		func() (config.Config, error) { return config.Config{}, errors.New("should not load serve config") },
		func() (config.Config, error) { return config.Config{}, errors.New("should not load migrate config") },
		&out,
	)
	if err != nil {
		t.Fatalf("run(version) error = %v", err)
	}
	if got, want := out.String(), "teilo 9.9.9-test\n"; got != want {
		t.Errorf("output = %q, want %q", got, want)
	}
}

func TestRunDefaultsToVersion010(t *testing.T) {
	if version != "0.1.0" {
		t.Errorf("version = %q, want %q", version, "0.1.0")
	}
}

func TestRunNoArgsReturnsUsageError(t *testing.T) {
	var out bytes.Buffer
	err := run(context.Background(), nil, nil, nil, &out)
	if err == nil {
		t.Fatal("run() error = nil, want usage error")
	}
	if !strings.Contains(err.Error(), "usage") {
		t.Errorf("error = %q, want usage hint", err)
	}
}

func TestRunUnknownCommand(t *testing.T) {
	var out bytes.Buffer
	err := run(context.Background(), []string{"bogus"}, nil, nil, &out)
	if err == nil {
		t.Fatal("run() error = nil, want unknown command error")
	}
	if !strings.Contains(err.Error(), "bogus") {
		t.Errorf("error = %q, want command name", err)
	}
}

func TestRunServeLoadsConfigAndReturnsNotImplemented(t *testing.T) {
	var out bytes.Buffer
	called := false
	load := func() (config.Config, error) {
		called = true
		return config.Config{Addr: ":8080"}, nil
	}
	err := run(context.Background(), []string{"serve"}, load, nil, &out)
	if !called {
		t.Fatal("serve did not call config loader")
	}
	if err == nil || !strings.Contains(err.Error(), "not implemented") {
		t.Fatalf("run(serve) error = %v, want not implemented", err)
	}
}

func TestRunServePropagatesConfigError(t *testing.T) {
	var out bytes.Buffer
	wantErr := errors.New("bad config")
	load := func() (config.Config, error) { return config.Config{}, wantErr }
	err := run(context.Background(), []string{"serve"}, load, nil, &out)
	if !errors.Is(err, wantErr) {
		t.Fatalf("run(serve) error = %v, want %v", err, wantErr)
	}
}

func TestRunServeRejectsUnknownFlag(t *testing.T) {
	var out bytes.Buffer
	called := false
	load := func() (config.Config, error) {
		called = true
		return config.Config{}, nil
	}
	err := run(context.Background(), []string{"serve", "--bogus"}, load, nil, &out)
	if err == nil {
		t.Fatal("run(serve --bogus) error = nil, want flag error")
	}
	if called {
		t.Error("serve loaded config despite invalid flags")
	}
}

func TestRunMigrateArgumentParsing(t *testing.T) {
	cases := []struct {
		name      string
		args      []string
		wantErr   string
		wantLoads int
	}{
		{name: "missing subcommand", args: []string{"migrate"}, wantErr: "usage", wantLoads: 0},
		{name: "unknown subcommand", args: []string{"migrate", "sideways"}, wantErr: "sideways", wantLoads: 0},
		{name: "up", args: []string{"migrate", "up"}, wantErr: "not implemented", wantLoads: 1},
		{name: "up extra arg", args: []string{"migrate", "up", "extra"}, wantErr: "usage", wantLoads: 0},
		{name: "down", args: []string{"migrate", "down"}, wantErr: "not implemented", wantLoads: 1},
		{name: "status", args: []string{"migrate", "status"}, wantErr: "not implemented", wantLoads: 1},
		{name: "create missing name", args: []string{"migrate", "create"}, wantErr: "usage", wantLoads: 0},
		{name: "create empty name", args: []string{"migrate", "create", ""}, wantErr: "usage", wantLoads: 0},
		{name: "create name", args: []string{"migrate", "create", "add_widgets"}, wantErr: "not implemented", wantLoads: 1},
		{name: "create extra arg", args: []string{"migrate", "create", "add_widgets", "extra"}, wantErr: "usage", wantLoads: 0},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			var out bytes.Buffer
			loads := 0
			load := func() (config.Config, error) {
				loads++
				return config.Config{DatabaseURL: "postgres://teilo:teilo-local-dev-only@postgres:5432/teilo"}, nil
			}
			err := run(context.Background(), tc.args, nil, load, &out)
			if err == nil {
				t.Fatalf("run(%v) error = nil, want error containing %q", tc.args, tc.wantErr)
			}
			if !strings.Contains(err.Error(), tc.wantErr) {
				t.Errorf("run(%v) error = %q, want containing %q", tc.args, err, tc.wantErr)
			}
			if loads != tc.wantLoads {
				t.Errorf("config loads = %d, want %d", loads, tc.wantLoads)
			}
		})
	}
}

func TestRunMigratePropagatesConfigError(t *testing.T) {
	var out bytes.Buffer
	wantErr := errors.New("bad migrate config")
	load := func() (config.Config, error) { return config.Config{}, wantErr }
	err := run(context.Background(), []string{"migrate", "up"}, nil, load, &out)
	if !errors.Is(err, wantErr) {
		t.Fatalf("run(migrate up) error = %v, want %v", err, wantErr)
	}
}
