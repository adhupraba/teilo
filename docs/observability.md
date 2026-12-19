# Observability

Observability design seeded from the approved
[design spec](superpowers/specs/2026-12-19-teilo-design.md) §6.3 and §9.1. Three layers:
in-process signals always on; vendor-neutral OpenTelemetry optional and no-op by default;
SigNoz as an optional self-hosted/Cloud backend.

## Always on (in-process only)

- `slog` structured logs (JSON in production, text in development), configured by
  `TEILO_LOG_LEVEL` and `TEILO_LOG_FORMAT`.
- Prometheus `/metrics`, `/healthz` (liveness) and `/readyz` (DB ping) on the main port.
- Nothing leaves the process. pprof is optional and bound only at `TEILO_ADMIN_ADDR` (unset
  means no admin listener).

## Optional OpenTelemetry

- OTel Go SDK instruments traces, metrics and logs (`otelhttp`, `otelpgx`, `otelslog`), but
  tracer/meter/logger providers are **no-ops unless `TEILO_OTEL_OTLP_ENDPOINT` is set**.
  Self-hosters run the same binary and it opens no outbound observability connection.
- When set, OTLP/HTTP exports to any OpenTelemetry backend, e.g. SigNoz (self-hosted or Cloud)
  or any OTLP receiver. Exporter failures never affect requests (bounded queue, drop on full,
  async export).
- **SigNoz optional profile:** `deploy/compose.observability.yml` (profile `observability`)
  starts self-hosted SigNoz (services and pinned images documented in Phase 5); the default
  Compose stack does not include it. The documented Collector configuration deletes/hashes
  disallowed attributes (`transform` / `redaction` processors) before export, so SigNoz only
  receives the already-safe stream.

## What is instrumented

- Server spans named by **route template** (`POST /v1/expenses/{id}`, never raw paths, since
  `/join/{token}` and `/v1/invites/{token}` contain secrets).
- DB spans with sanitised statements (placeholders, no args); W3C trace context propagated
  in/out; worker job spans; outbound FCM/Admin API spans.
- Metrics: RED by route + status, sync pull latency and batch size, change-log lag, outbox
  age/failures, DB pool usage, rate-limit hits, SSE connections.

## PII rules (enforced in code + tests)

- Logs, span attributes, metric labels, error strings and `problem+json` must never contain
  emails, display names, tokens/JWTs, invite tokens, push tokens, descriptions, notes, comments
  or amounts.
- Request/response bodies and query strings are never recorded.
- Span attributes go through the allowlisting helper (`obs.Attr`); metric labels are bounded
  enums; routes are templates. A pseudonymous `user_id` is allowed. Client IP stays in memory
  for rate limiting and is not logged.
- Unit tests scan captured log and span data for fixture secrets (email, token, description).
- Defence in depth: the SigNoz Collector configuration also deletes/hashes disallowed
  attributes before they reach the backend.
- Telemetry export is off by default; there is no analytics, crash reporting or ads.

## Dashboards and docs (filled through implementation)

- SigNoz dashboards for RED, sync latency/batch size, change-log lag, outbox age/failures, DB
  pool, rate limits and SSE connections; enablement steps, Collector filters and pinned image
  digests are documented here in Phase 5.

## Related docs

- [Architecture overview](architecture.md)
- [Privacy](privacy.md)
- [Self-hosting](self-hosting.md)
- [Verify register](verify-register.md)

## Sources

- [Design spec](superpowers/specs/2026-12-19-teilo-design.md) §6.3, §9.1, §10.2.
