# Architecture decision records

This index lists the accepted architecture decision records (ADRs) for Teilo. Each record captures
one durable decision, the context that forced it and the consequences the team accepts. New records
follow [the ADR template](template.md) and are added to the table below in the same change.

| ADR | Decision | Status |
|---|---|---|
| [ADR-0001 — Local-first offline sync](0001-local-first-offline-sync.md) | Drift/SQLite source of truth, outbox, cursor sync, deterministic conflict policy | Accepted |
| [ADR-0002 — Modular monolith on PostgreSQL](0002-modular-monolith-postgres.md) | One Go binary (HTTP + in-process worker) and PostgreSQL 19 as a modular monolith | Accepted |
| [ADR-0003 — Supabase Auth and Neon-hosted PostgreSQL](0003-supabase-auth-neon-host.md) | Supabase Auth for identity, Neon Free recommended for hosted Postgres, server provider-neutral | Accepted |
| [ADR-0004 — One currency per group in int64 minor units](0004-one-currency-per-group-int64.md) | Integer minor units, one ISO 4217 currency per group, no FX, largest-remainder splits | Accepted |
| [ADR-0005 — Contract-first REST with OpenAPI and sqlc](0005-contract-first-rest-openapi-sqlc.md) | OpenAPI 3.1 contract, `net/http` + oapi-codegen, pgx/v5 + sqlc, idempotency keys | Accepted |
| [ADR-0006 — OpenTelemetry no-op by default with PII masking](0006-otel-noop-default-pii-masking.md) | In-process observability always on; OTLP export only when configured; PII allowlist | Accepted |
| [ADR-0007 — Kern Glass and groups-first design direction](0007-kern-glass-groups-first-design.md) | Kern Glass visual direction, groups-first information architecture, design source authority | Accepted |
| [ADR-0008 — Notification-driven worker and SSE wake-ups](0008-notification-driven-worker-sse.md) | `LISTEN/NOTIFY` worker with lazy re-arm, no idle DB tickers, SSE cursor wake-ups with fallback poll only while disconnected | Accepted |

## Template

- [ADR template](template.md) — status, context, decision, consequences, alternatives and follow-ups.

## Sources

- [Design spec](../superpowers/specs/2026-12-19-teilo-design.md) §4, §6, §7 and §13 (approaches,
  architecture, UI direction and resolved owner decisions).
- [Documentation index](../README.md)
