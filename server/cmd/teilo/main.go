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
	"strings"
	"syscall"

	"github.com/adhupraba/teilo/server/internal/config"
)

// version is overridden at build time with -ldflags "-X main.version=...".
var version = "0.1.0"

const usageText = "usage: teilo serve | migrate <up|down|status|create <name>> | version"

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
		return runServe(ctx, cfg)
	case "migrate":
		return runMigrate(ctx, args[1:], loadMigrate)
	default:
		return fmt.Errorf("unknown command %q: %s", args[0], usageText)
	}
}

func runServe(ctx context.Context, cfg config.Config) error {
	_ = ctx
	_ = cfg
	return errors.New("serve is not implemented yet")
}

func runMigrate(ctx context.Context, args []string, loadMigrate func() (config.Config, error)) error {
	if len(args) == 0 {
		return errors.New("usage: teilo migrate <up|down|status|create <name>>")
	}

	switch args[0] {
	case "up", "down", "status":
		if len(args) != 1 {
			return errors.New("usage: teilo migrate <up|down|status|create <name>>")
		}
		return runMigrateCommand(ctx, args[0], "", loadMigrate)
	case "create":
		if len(args) != 2 || strings.TrimSpace(args[1]) == "" {
			return errors.New("usage: teilo migrate create <name>")
		}
		return runMigrateCommand(ctx, args[0], args[1], loadMigrate)
	default:
		return fmt.Errorf("unknown migrate subcommand %q: usage: teilo migrate <up|down|status|create <name>>", args[0])
	}
}

func runMigrateCommand(ctx context.Context, subcommand, name string, loadMigrate func() (config.Config, error)) error {
	_ = ctx
	_ = name
	if loadMigrate == nil {
		return errors.New("migrate: config loader is not configured")
	}
	if _, err := loadMigrate(); err != nil {
		return err
	}
	return fmt.Errorf("migrate %s is not implemented yet", subcommand)
}
