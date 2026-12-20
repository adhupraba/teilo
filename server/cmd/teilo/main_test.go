package main

import (
	"bytes"
	"context"
	"errors"
	"io"
	"net/url"
	"os"
	"path/filepath"
	"strings"
	"testing"

	"github.com/adhupraba/teilo/server/internal/config"
	"github.com/adhupraba/teilo/server/internal/testdb"
	"github.com/jackc/pgx/v5/pgxpool"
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

func TestRunServeLoadsConfigAndInvokesServer(t *testing.T) {
	var out bytes.Buffer
	loaded := false
	called := false
	cfg := config.Config{Addr: "127.0.0.1:0"}
	deps := cliDeps{
		serve: func(ctx context.Context, got config.Config) error {
			called = true
			if ctx == nil {
				t.Fatal("serve context is nil")
			}
			if got.Addr != cfg.Addr {
				t.Errorf("serve cfg.Addr = %q, want %q", got.Addr, cfg.Addr)
			}
			return nil
		},
	}
	load := func() (config.Config, error) {
		loaded = true
		return cfg, nil
	}
	err := runWithDeps(context.Background(), []string{"serve"}, load, nil, &out, deps)
	if err != nil {
		t.Fatalf("run(serve) error = %v", err)
	}
	if !loaded {
		t.Fatal("serve did not call config loader")
	}
	if !called {
		t.Fatal("serve did not invoke server runner")
	}
}

func TestRunServePropagatesServerError(t *testing.T) {
	var out bytes.Buffer
	wantErr := errors.New("listen failed")
	deps := cliDeps{
		serve: func(context.Context, config.Config) error { return wantErr },
	}
	load := func() (config.Config, error) { return config.Config{Addr: ":8080"}, nil }
	err := runWithDeps(context.Background(), []string{"serve"}, load, nil, &out, deps)
	if !errors.Is(err, wantErr) {
		t.Fatalf("run(serve) error = %v, want %v", err, wantErr)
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

type migrateCall struct {
	subcommand string
	name       string
	cfg        config.Config
}

func TestRunMigrateArgumentParsing(t *testing.T) {
	cases := []struct {
		name      string
		args      []string
		wantErr   string
		wantLoads int
		wantSub   string
		wantName  string
	}{
		{name: "missing subcommand", args: []string{"migrate"}, wantErr: "usage", wantLoads: 0},
		{name: "unknown subcommand", args: []string{"migrate", "sideways"}, wantErr: "sideways", wantLoads: 0},
		{name: "up", args: []string{"migrate", "up"}, wantErr: "stub migrate failure", wantLoads: 1, wantSub: "up"},
		{name: "up extra arg", args: []string{"migrate", "up", "extra"}, wantErr: "usage", wantLoads: 0},
		{name: "down", args: []string{"migrate", "down"}, wantErr: "stub migrate failure", wantLoads: 1, wantSub: "down"},
		{name: "status", args: []string{"migrate", "status"}, wantErr: "stub migrate failure", wantLoads: 1, wantSub: "status"},
		{name: "create missing name", args: []string{"migrate", "create"}, wantErr: "usage", wantLoads: 0},
		{name: "create empty name", args: []string{"migrate", "create", ""}, wantErr: "usage", wantLoads: 0},
		{name: "create name", args: []string{"migrate", "create", "add_widgets"}, wantErr: "stub migrate failure", wantLoads: 1, wantSub: "create", wantName: "add_widgets"},
		{name: "create extra arg", args: []string{"migrate", "create", "add_widgets", "extra"}, wantErr: "usage", wantLoads: 0},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			var out bytes.Buffer
			loads := 0
			var calls []migrateCall
			load := func() (config.Config, error) {
				loads++
				return config.Config{DatabaseURL: "postgres://teilo:teilo-local-dev-only@postgres:5432/teilo"}, nil
			}
			deps := cliDeps{
				serve: func(context.Context, config.Config) error {
					t.Fatal("migrate must not invoke serve")
					return nil
				},
				migrate: func(_ context.Context, subcommand, name string, cfg config.Config, _ io.Writer, _ string) error {
					calls = append(calls, migrateCall{subcommand: subcommand, name: name, cfg: cfg})
					return errors.New("stub migrate failure")
				},
			}
			err := runWithDeps(context.Background(), tc.args, nil, load, &out, deps)
			if err == nil {
				t.Fatalf("run(%v) error = nil, want error containing %q", tc.args, tc.wantErr)
			}
			if !strings.Contains(err.Error(), tc.wantErr) {
				t.Errorf("run(%v) error = %q, want containing %q", tc.args, err, tc.wantErr)
			}
			if loads != tc.wantLoads {
				t.Errorf("config loads = %d, want %d", loads, tc.wantLoads)
			}
			if tc.wantSub == "" {
				if len(calls) != 0 {
					t.Errorf("migrate calls = %+v, want none", calls)
				}
				return
			}
			if len(calls) != 1 {
				t.Fatalf("migrate calls = %+v, want one call", calls)
			}
			if calls[0].subcommand != tc.wantSub || calls[0].name != tc.wantName {
				t.Errorf("migrate call = %+v, want sub=%q name=%q", calls[0], tc.wantSub, tc.wantName)
			}
			if calls[0].cfg.DatabaseURL == "" {
				t.Error("migrate call received empty DatabaseURL")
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

func schemaDSN(t *testing.T, pool *pgxpool.Pool) string {
	t.Helper()
	connCfg := pool.Config().ConnConfig
	schema := connCfg.RuntimeParams["search_path"]
	if schema == "" {
		t.Fatal("test pool has no search_path runtime param")
	}
	parsed, err := url.Parse(connCfg.ConnString())
	if err != nil {
		t.Fatalf("parse test DSN: %v", err)
	}
	query := parsed.Query()
	query.Set("search_path", schema)
	parsed.RawQuery = query.Encode()
	return parsed.String()
}

func TestRunMigrateInvalidDSNDoesNotLeakSecret(t *testing.T) {
	const secret = "synthetic-migrate-secret-value"
	cases := []struct {
		name string
		dsn  string
	}{
		{name: "url", dsn: "postgres://teilo:" + secret + "@127.0.0.1:notaport/teilo_test?sslmode=disable"},
		{name: "keyword", dsn: "host=127.0.0.1 port=notaport user=teilo password=" + secret + " dbname=teilo"},
	}
	for _, tc := range cases {
		t.Run(tc.name, func(t *testing.T) {
			var out bytes.Buffer
			load := func() (config.Config, error) {
				return config.Config{DatabaseURL: tc.dsn}, nil
			}
			err := run(context.Background(), []string{"migrate", "up"}, nil, load, &out)
			if err == nil {
				t.Fatal("run(migrate up) with malformed database URL error = nil, want error")
			}
			if !strings.Contains(err.Error(), "invalid connection string") {
				t.Errorf("error = %q, want safe invalid connection string message", err)
			}
			if strings.Contains(err.Error(), secret) {
				t.Fatalf("error leaked database secret: %q", err)
			}
		})
	}
}

func TestRunMigrateStatusDownUpAgainstPostgres(t *testing.T) {
	pool := testdb.NewPool(t)
	dsn := schemaDSN(t, pool)
	load := func() (config.Config, error) {
		return config.Config{DatabaseURL: dsn}, nil
	}

	runMigrate := func(args ...string) string {
		t.Helper()
		var out bytes.Buffer
		if err := run(context.Background(), append([]string{"migrate"}, args...), nil, load, &out); err != nil {
			t.Fatalf("run(migrate %v) error = %v", args, err)
		}
		return out.String()
	}

	status := runMigrate("status")
	if !strings.Contains(status, "applied") || !strings.Contains(status, "00001_init.sql") {
		t.Fatalf("status after testdb migrate = %q, want applied 00001_init.sql", status)
	}

	if out := runMigrate("down"); !strings.Contains(out, "migrate down: ok") {
		t.Fatalf("down output = %q, want ok", out)
	}
	status = runMigrate("status")
	if !strings.Contains(status, "pending") {
		t.Fatalf("status after down = %q, want pending", status)
	}

	if out := runMigrate("up"); !strings.Contains(out, "migrate up: ok") {
		t.Fatalf("up output = %q, want ok", out)
	}
	status = runMigrate("status")
	if !strings.Contains(status, "applied") {
		t.Fatalf("status after up = %q, want applied", status)
	}
}

func TestRunMigrateCreateWritesGooseFile(t *testing.T) {
	dir := t.TempDir()
	var out bytes.Buffer
	load := func() (config.Config, error) {
		return config.Config{DatabaseURL: "postgres://teilo:teilo-local-dev-only@postgres:5432/teilo"}, nil
	}
	deps := cliDeps{
		serve:      func(context.Context, config.Config) error { return errors.New("unexpected serve") },
		migrate:    runMigrateCommand,
		migrateDir: dir,
	}
	if err := runWithDeps(context.Background(), []string{"migrate", "create", "add_widgets"}, nil, load, &out, deps); err != nil {
		t.Fatalf("create first migration error = %v", err)
	}
	if err := runWithDeps(context.Background(), []string{"migrate", "create", "second_change"}, nil, load, &out, deps); err != nil {
		t.Fatalf("create second migration error = %v", err)
	}
	entries, err := os.ReadDir(dir)
	if err != nil {
		t.Fatalf("read migrations dir: %v", err)
	}
	if len(entries) != 2 {
		t.Fatalf("created files = %d, want 2", len(entries))
	}
	first := filepath.Join(dir, "00001_add_widgets.sql")
	second := filepath.Join(dir, "00002_second_change.sql")
	for _, path := range []string{first, second} {
		data, err := os.ReadFile(path)
		if err != nil {
			t.Fatalf("read created migration %s: %v", filepath.Base(path), err)
		}
		text := string(data)
		if !strings.Contains(text, "-- +goose Up") || !strings.Contains(text, "-- +goose Down") {
			t.Errorf("migration %s missing goose markers: %q", filepath.Base(path), text)
		}
	}
}

func TestRunMigrateCreateRejectsUnsafeName(t *testing.T) {
	for _, name := range []string{"../escape", "with space", "a/b", ".hidden"} {
		t.Run(name, func(t *testing.T) {
			dir := t.TempDir()
			var out bytes.Buffer
			load := func() (config.Config, error) {
				return config.Config{DatabaseURL: "postgres://teilo:teilo-local-dev-only@postgres:5432/teilo"}, nil
			}
			deps := cliDeps{
				serve:      func(context.Context, config.Config) error { return errors.New("unexpected serve") },
				migrate:    runMigrateCommand,
				migrateDir: dir,
			}
			err := runWithDeps(context.Background(), []string{"migrate", "create", name}, nil, load, &out, deps)
			if err == nil {
				t.Fatalf("create with unsafe name %q error = nil, want error", name)
			}
			entries, readErr := os.ReadDir(dir)
			if readErr != nil {
				t.Fatalf("read migrations dir: %v", readErr)
			}
			if len(entries) != 0 {
				t.Errorf("unsafe create wrote %d files", len(entries))
			}
		})
	}
}
