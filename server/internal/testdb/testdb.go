// Package testdb provides an isolated PostgreSQL test database harness for
// integration tests. By default it starts a postgres:19 testcontainer (image
// overridable with TEILO_TEST_POSTGRES_IMAGE). When POSTGRES_TEST_DSN is set,
// that DSN is used instead and Docker is not required.
package testdb

import (
	"context"
	"crypto/rand"
	"encoding/hex"
	"os"
	"strings"
	"testing"
	"time"

	"github.com/adhupraba/teilo/server/migrations"
	"github.com/jackc/pgx/v5"
	"github.com/jackc/pgx/v5/pgxpool"
	"github.com/testcontainers/testcontainers-go"
	"github.com/testcontainers/testcontainers-go/modules/postgres"
)

const defaultImage = "postgres:19"

// NewPool returns a pool bound to a fresh, migrated schema. In DSN mode the
// schema is created on the shared server; otherwise a postgres testcontainer
// is started for this test and torn down by t.Cleanup.
func NewPool(t testing.TB) *pgxpool.Pool {
	t.Helper()
	return NewPoolWithTracer(t, nil)
}

// NewPoolWithTracer is NewPool with a pgx query tracer installed on the
// connection config before the pool is created. It is used by instrumentation
// tests to capture DB spans without duplicating schema setup.
func NewPoolWithTracer(t testing.TB, tracer pgx.QueryTracer) *pgxpool.Pool {
	t.Helper()

	setupCtx, cancel := context.WithTimeout(context.Background(), 2*time.Minute)
	defer cancel()

	dsn := os.Getenv("POSTGRES_TEST_DSN")
	if dsn == "" {
		dsn = startContainer(t, setupCtx)
	}

	cfg, err := pgxpool.ParseConfig(dsn)
	if err != nil {
		t.Fatalf("testdb: parse DSN: invalid connection string")
	}
	if tracer != nil {
		cfg.ConnConfig.Tracer = tracer
	}
	schema := uniqueSchemaName(t)

	adminCfg := cfg.ConnConfig.Copy()
	delete(adminCfg.RuntimeParams, "search_path")
	admin, err := pgx.ConnectConfig(setupCtx, adminCfg)
	if err != nil {
		t.Fatalf("testdb: connect admin: %v", err)
	}
	quotedSchema := pgx.Identifier{schema}.Sanitize()
	if _, err := admin.Exec(setupCtx, "CREATE SCHEMA "+quotedSchema); err != nil {
		_ = admin.Close(setupCtx)
		t.Fatalf("testdb: create schema: %v", err)
	}
	if err := admin.Close(setupCtx); err != nil {
		t.Fatalf("testdb: close admin connection: %v", err)
	}

	cfg.ConnConfig.RuntimeParams["search_path"] = schema
	pool, err := pgxpool.NewWithConfig(setupCtx, cfg)
	if err != nil {
		t.Fatalf("testdb: create pool: %v", err)
	}

	t.Cleanup(func() {
		pool.Close()
		cleanupCtx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
		defer cancel()
		conn, err := pgx.ConnectConfig(cleanupCtx, adminCfg)
		if err != nil {
			return
		}
		_, _ = conn.Exec(cleanupCtx, "DROP SCHEMA IF EXISTS "+quotedSchema+" CASCADE")
		_ = conn.Close(cleanupCtx)
	})

	if err := migrations.Up(setupCtx, pool); err != nil {
		t.Fatalf("testdb: migrate up: %v", err)
	}
	return pool
}

func startContainer(t testing.TB, ctx context.Context) string {
	t.Helper()
	image := os.Getenv("TEILO_TEST_POSTGRES_IMAGE")
	if image == "" {
		image = defaultImage
	}
	ctr, err := postgres.Run(
		ctx,
		image,
		postgres.WithDatabase("teilo_test"),
		postgres.WithUsername("postgres"),
		postgres.WithPassword("postgres"),
		postgres.BasicWaitStrategies(),
	)
	testcontainers.CleanupContainer(t, ctr)
	if err != nil {
		t.Fatalf("testdb: start postgres container (%s): %v", image, err)
	}
	dsn, err := ctr.ConnectionString(ctx, "sslmode=disable")
	if err != nil {
		t.Fatalf("testdb: container connection string: %v", err)
	}
	return dsn
}

func uniqueSchemaName(t testing.TB) string {
	t.Helper()
	var b [8]byte
	if _, err := rand.Read(b[:]); err != nil {
		t.Fatalf("testdb: random schema name: %v", err)
	}
	return "teilo_test_" + hex.EncodeToString(b[:])
}

// Reset truncates every table in the current test schema except
// goose_db_version, restarting identity sequences and restoring the sync_meta
// singleton row.
func Reset(t testing.TB, pool *pgxpool.Pool) {
	t.Helper()
	ctx, cancel := context.WithTimeout(context.Background(), 30*time.Second)
	defer cancel()

	rows, err := pool.Query(ctx, `
		SELECT tablename
		FROM pg_tables
		WHERE schemaname = current_schema()
		  AND tablename <> 'goose_db_version'
		ORDER BY tablename
	`)
	if err != nil {
		t.Fatalf("testdb: list tables: %v", err)
	}
	var tables []string
	hasSyncMeta := false
	for rows.Next() {
		var name string
		if err := rows.Scan(&name); err != nil {
			rows.Close()
			t.Fatalf("testdb: scan table name: %v", err)
		}
		tables = append(tables, pgx.Identifier{name}.Sanitize())
		if name == "sync_meta" {
			hasSyncMeta = true
		}
	}
	rows.Close()
	if err := rows.Err(); err != nil {
		t.Fatalf("testdb: iterate tables: %v", err)
	}
	if len(tables) > 0 {
		query := "TRUNCATE TABLE " + strings.Join(tables, ", ") + " RESTART IDENTITY CASCADE"
		if _, err := pool.Exec(ctx, query); err != nil {
			t.Fatalf("testdb: truncate tables: %v", err)
		}
	}
	if hasSyncMeta {
		if _, err := pool.Exec(ctx, `INSERT INTO sync_meta (id, pruned_before_seq) VALUES (true, 0)`); err != nil {
			t.Fatalf("testdb: restore sync_meta: %v", err)
		}
	}
}
