# ADR-0005 — Contract-first REST with OpenAPI and sqlc

## Status

Accepted — 2026-12-19

## Context

The Flutter app and Go server must agree on a typed, versioned HTTP interface for a mobile-first
sync protocol. The server also needs ledger-safe SQL with explicit transactions, compile-time
type safety and predictable idempotency for retried offline mutations. The design spec (§4, §6.3,
§6.5, §13) decides the API shape, Go HTTP and data-access stacks, and rejects heavier RPC
frameworks, web frameworks and ORMs. The project favours standard-library Go and the free,
open-source toolchain.

## Decision

Adopt contract-first REST and explicit SQL access:

- **OpenAPI 3.1 contract.** `api/openapi.yaml` is the source of truth for the REST API. Go server
  interfaces and strict handlers are generated with `oapi-codegen`; request validation runs via
  `kin-openapi` middleware, and the spec is served at `/api/openapi.yaml` with a static docs page
  at `/docs`. JSON is UTF-8 only, timestamps are RFC 3339 UTC, ids are UUIDv7 strings and money
  amounts use `amount_minor`.
- **Standard-library HTTP.** Routing uses Go 1.27 `net/http` ServeMux patterns with the generated
  strict server and a short hand-written middleware chain: recover, request id, access log, body
  limit (1 MiB), rate limit, auth (public routes exempt), idempotency (mutations), handler.
  There is no web framework, no DI container and no Cobra CLI.
- **pgx/v5 + sqlc without an ORM.** Hand-written SQL lives in `server/sql/` and `sqlc` generates
  typed functions called inside explicit `pgx.Tx` transactions (`q.WithTx(tx)`). Raw pgx is used
  where sqlc is too rigid. Generated code is committed and drift-checked in CI; `sqlc` is a build
  tool, not a runtime dependency. Ledger SQL (`UPDATE … WHERE version = $n RETURNING`,
  `FOR UPDATE SKIP LOCKED`, change-log joins, `INSERT … ON CONFLICT` idempotency) stays visible.
- **Resource-oriented mutations and idempotency.** Every mutation carries `Idempotency-Key`
  (UUIDv7); the key is scoped to `(user_id, key)` and bound to the request method and route
  template (reuse on another route returns 422 `idempotency_key_reused`). The key row is inserted
  in the mutation transaction so concurrent identical retries block on the unique index; only
  committed 2xx outcomes are stored (status and body, 24 h) and replayed verbatim, and failures
  roll back and cache nothing. State-replacement mutations carry `base_version` and answer 409
  `conflict_version` on mismatch; command endpoints enforce live invariants instead.
- **Errors and reads.** Errors are RFC 9457 `application/problem+json` with stable `code` values,
  and invisible resources return 404. All entity reads come from the local database; `GET /v1/sync`
  pulls cursor batches, bootstrap and group snapshots seed state, and `GET /v1/activity` is the
  one paginated read-through exception. SSE `GET /v1/sync/watch` provides cursor wake-ups.
- **Hand-written Dart client.** The Flutter app uses Dio with interceptors and hand-written typed
  methods over freezed/json_serializable DTOs rather than generating a Dart client.

## Consequences

- The contract is checked at compile time on the server and validated at runtime, while ledger
  SQL stays explicit, reviewable and easy to test under concurrency.
- CI must lint the OpenAPI contract (`vacuum`), check generated Go code for drift, and keep
  generated artifacts in sync with the spec and SQL.
- The team forgoes framework conveniences (routing helpers, ORM migrations/models, generated Dart
  clients) and owns a small middleware chain, explicit scanning where needed and manual DTO
  definitions.
- Rejections are never cached, so an offline client must retry a rejected mutation under a fresh
  idempotency key; accepted 2xx replays are safe for retries within 24 hours.
- Idempotency storage requires periodic cleanup; in a hosted suspend-aware deployment the cleanup
  is opportunistic rather than timer-driven (ADR-0008).

## Alternatives considered

| Alternative | Why it was not chosen |
|---|---|
| GraphQL or gRPC | Additional tooling weight and client stack for no benefit to this mobile client and simple resource mutations. |
| chi, Gin, Echo or Fiber | ServeMux patterns cover routing; framework context/binding layers reduce standard-library compatibility and add dependency surface. |
| GORM, ent, sqlx, Bun or go-jet | Reflection, hooks, hidden soft-delete/query conventions or manual scanning get in the way of ledger-safe SQL and type safety; sqlc + pgx keep transactions explicit. |
| Generated Dart API client | Extra codegen and coupling for a small REST surface; typed hand-written Dio methods keep DTOs and failure mapping explicit. |

## Follow-ups

- Verify the OpenAPI lint and `sqlc`/`oapi-codegen` drift checks in CI and pin tool versions.
- Verify static docs serving at `/docs` and OpenAPI middleware validation at implementation.
