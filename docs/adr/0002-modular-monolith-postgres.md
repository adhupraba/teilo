# ADR-0002 — Modular monolith on PostgreSQL 19

## Status

Accepted — 2026-12-19

## Context

Teilo needs a Go backend that serves the REST API, runs notification and account-deletion jobs,
writes ledger and change-log data transactionally and stays easy for self-hosters to run. The
product is a small open-source mobile app with a free-tier hosting constraint and no team-scale
traffic that justifies distributed systems operations. The design spec (§4, §6.3, §6.4, §13)
requires ACID ledger integrity, a job queue, change notifications and consistent sync snapshots,
and owner decisions select PostgreSQL 19 and a single Go server binary.

## Decision

Build a modular monolith:

- **One Go binary.** `teilo` provides `serve` (HTTP API + in-process background worker + SSE hub),
  `migrate up|down|status|create` and `version`. DI is explicit constructors wired in `cmd/teilo`
  with no container library; the CLI uses the standard `flag` package. Graceful shutdown handles
  SIGINT/SIGTERM and flips readiness before draining.
- **PostgreSQL 19.** All persistent state lives in PostgreSQL 19. Handlers are thin; a domain
  service opens one `pgx.Tx` transaction that writes the entity and bumps its version, appends
  activity and `change_log` rows, inserts a `notification_outbox` row and calls
  `pg_notify('teilo_changes', …)` inside the transaction. `FOR UPDATE SKIP LOCKED` claims outbox
  and deletion jobs; JSONB holds preferences and payloads; full-text support is available.
- **Internal module boundaries.** Code is organised under `internal/` by domain and capability
  (`httpapi`, `auth`, `accounts`, `groups`, `expenses`, `settlements`, `comments`, `activity`,
  `sync`, `money`, `notifications`, `ratelimit`, `obs`, `store`, `idgen`, `config`), keeping
  boundaries clear without network services or separate deployments.
- **Migrations.** Goose SQL migrations are embedded in the binary and run by `teilo migrate`.
- **Development stack.** Docker Compose provides Postgres plus Mailpit for local development;
  deployment is a one-shot migrate container followed by the API container and `postgres:19`.
- **Outbox and notifications.** Notification delivery uses a transactional `notification_outbox`
  table processed in-process behind a `PushSender` interface, with FCM as the first sender.
- **SSE and worker wake-ups.** A dedicated Postgres LISTEN connection powers SSE wake-ups and
  worker notifications; lazy re-arm handles hosted databases that suspend idle compute (ADR-0008).

## Consequences

- One deployable unit and one database keep self-hosting and local development simple, and
  transactions can atomically cover entity state, version, activity, change log and notification
  outbox.
- Scaling is vertical or by running more stateless API instances; in-memory rate limits are
  approximate across instances by documented design, and the worker is designed so multiple
  instances can claim jobs safely.
- No network boundaries between modules means discipline is required in package APIs, tests and
  reviews to prevent coupling.
- Shared-database transactions are the main correctness mechanism, so ledger SQL must stay explicit
  and well-tested rather than hidden behind generated hooks.

## Alternatives considered

| Alternative | Why it was not chosen |
|---|---|
| Microservices | Operational cost and distributed-transaction complexity with no benefit at this product size; one team and one database are simpler and safer for ledger integrity. |
| Managed backend-as-a-service | Not Go, not self-hostable by users, and would fragment the domain logic and change-log/sync model the app requires. |
| Separate API and worker services from day one | Extra deployment surface; an in-process worker with an enable flag meets the needs and can be split later if operationally necessary. |

## Follow-ups

- Verify the `postgres:19` image tag and record production migration/deployment runbooks.
- Keep an explicit no-idle-SQL integration test (fake clock) as the worker and SSE listener evolve.
