// Command teilo is the Teilo API server, migration runner and version reporter.
package main

import (
	"context"
	"errors"
	"flag"
	"fmt"
	"io"
	"os"
	"os/signal"
	"path/filepath"
	"regexp"
	"strings"
	"syscall"
	"time"

	"github.com/adhupraba/teilo/server/internal/config"
	"github.com/adhupraba/teilo/server/internal/httpapi"
	"github.com/adhupraba/teilo/server/migrations"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/pressly/goose/v3"
)

// version is overridden at build time with -ldflags "-X main.version=...".
var version = "0.1.0"

const usageText = "usage: teilo serve | migrate <up|down|status|create <name>> | version"

const (
	defaultMigrationsDir  = "migrations"
	migrateConnectTimeout = 10 * time.Second
)

var migrationNameRe = regexp.MustCompile(`^[A-Za-z0-9][A-Za-z0-9_-]{0,79}$`)

type cliDeps struct {
	serve      func(context.Context, config.Config) error
	migrate    func(context.Context, string, string, config.Config, io.Writer, string) error
	migrateDir string
}

func main() {
	ctx, stop := signal.NotifyContext(context.Background(), os.Interrupt, syscall.SIGTERM)
	defer stop()

	if err := run(ctx, os.Args[1:], config.Load, config.LoadForMigrate, os.Stdout); err != nil {
		fmt.Fprintf(os.Stderr, "teilo: %v\n", err)
		os.Exit(1)
	}
}

func run(
	ctx context.Context,
	args []string,
	loadServe func() (config.Config, error),
	loadMigrate func() (config.Config, error),
	stdout io.Writer,
) error {
	return runWithDeps(ctx, args, loadServe, loadMigrate, stdout, cliDeps{
		serve:      runServe,
		migrate:    runMigrateCommand,
		migrateDir: defaultMigrationsDir,
	})
}

func runWithDeps(
	ctx context.Context,
	args []string,
	loadServe func() (config.Config, error),
	loadMigrate func() (config.Config, error),
	stdout io.Writer,
	deps cliDeps,
) error {
	if deps.migrate == nil {
		deps.migrate = runMigrateCommand
	}
	if strings.TrimSpace(deps.migrateDir) == "" {
		deps.migrateDir = defaultMigrationsDir
	}
	if len(args) == 0 {
		return errors.New(usageText)
	}

	switch args[0] {
	case "version":
		if len(args) != 1 {
			return errors.New("usage: teilo version")
		}
		_, err := fmt.Fprintf(stdout, "teilo %s\n", version)
		return err
	case "serve":
		fs := flag.NewFlagSet("serve", flag.ContinueOnError)
		fs.SetOutput(io.Discard)
		if err := fs.Parse(args[1:]); err != nil {
			return fmt.Errorf("serve: %w", err)
		}
		if fs.NArg() != 0 {
			return errors.New("usage: teilo serve")
		}
		if loadServe == nil {
			return errors.New("serve: config loader is not configured")
		}
		cfg, err := loadServe()
		if err != nil {
			return err
		}
		if deps.serve == nil {
			return errors.New("serve: runner is not configured")
		}
		return deps.serve(ctx, cfg)
	case "migrate":
		return runMigrate(ctx, args[1:], loadMigrate, stdout, deps)
	default:
		return fmt.Errorf("unknown command %q: %s", args[0], usageText)
	}
}

func runServe(ctx context.Context, cfg config.Config) error {
	return httpapi.Serve(ctx, cfg, version)
}

func runMigrate(
	ctx context.Context,
	args []string,
	loadMigrate func() (config.Config, error),
	stdout io.Writer,
	deps cliDeps,
) error {
	if len(args) == 0 {
		return errors.New("usage: teilo migrate <up|down|status|create <name>>")
	}

	switch args[0] {
	case "up", "down", "status":
		if len(args) != 1 {
			return errors.New("usage: teilo migrate <up|down|status|create <name>>")
		}
		return runMigrateSubcommand(ctx, args[0], "", loadMigrate, stdout, deps)
	case "create":
		if len(args) != 2 || strings.TrimSpace(args[1]) == "" {
			return errors.New("usage: teilo migrate create <name>")
		}
		return runMigrateSubcommand(ctx, args[0], args[1], loadMigrate, stdout, deps)
	default:
		return fmt.Errorf("unknown migrate subcommand %q: usage: teilo migrate <up|down|status|create <name>>", args[0])
	}
}

func runMigrateSubcommand(
	ctx context.Context,
	subcommand, name string,
	loadMigrate func() (config.Config, error),
	stdout io.Writer,
	deps cliDeps,
) error {
	if loadMigrate == nil {
		return errors.New("migrate: config loader is not configured")
	}
	cfg, err := loadMigrate()
	if err != nil {
		return err
	}
	if deps.migrate == nil {
		return errors.New("migrate: runner is not configured")
	}
	return deps.migrate(ctx, subcommand, name, cfg, stdout, deps.migrateDir)
}

func runMigrateCommand(
	ctx context.Context,
	subcommand, name string,
	cfg config.Config,
	stdout io.Writer,
	migrationsDir string,
) error {
	if ctx == nil {
		ctx = context.Background()
	}
	if stdout == nil {
		stdout = io.Discard
	}

	if subcommand == "create" {
		if !migrationNameRe.MatchString(name) {
			return errors.New("migrate create: name must contain only letters, digits, underscores or hyphens")
		}
		dir := strings.TrimSpace(migrationsDir)
		if dir == "" {
			dir = defaultMigrationsDir
		}
		goose.SetSequential(true)
		if err := goose.CreateWithTemplate(nil, dir, nil, name, "sql"); err != nil {
			return fmt.Errorf("migrate create: %w", err)
		}
		return nil
	}

	poolCfg, err := pgxpool.ParseConfig(cfg.DatabaseURL)
	if err != nil {
		// pgconn.ParseConfigError includes the raw connection string; return a
		// static error so malformed DSNs never print credentials.
		return errors.New("migrate: parse database config: invalid connection string")
	}
	poolCfg.MaxConns = 1
	poolCfg.ConnConfig.ConnectTimeout = migrateConnectTimeout
	pool, err := pgxpool.NewWithConfig(ctx, poolCfg)
	if err != nil {
		return fmt.Errorf("migrate: create database pool: %w", err)
	}
	defer pool.Close()

	switch subcommand {
	case "up":
		if err := migrations.Up(ctx, pool); err != nil {
			return err
		}
		_, err := fmt.Fprintln(stdout, "migrate up: ok")
		return err
	case "down":
		if err := migrations.Down(ctx, pool); err != nil {
			return err
		}
		_, err := fmt.Fprintln(stdout, "migrate down: ok")
		return err
	case "status":
		status, err := migrations.Status(ctx, pool)
		if err != nil {
			return err
		}
		for _, entry := range status {
			var version int64
			var source string
			if entry.Source != nil {
				version = entry.Source.Version
				source = filepath.Base(entry.Source.Path)
			}
			if _, err := fmt.Fprintf(stdout, "%d %s %s\n", version, entry.State, source); err != nil {
				return err
			}
		}
		return nil
	default:
		return fmt.Errorf("unknown migrate subcommand %q", subcommand)
	}
}
