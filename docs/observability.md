# Observability

Observability design seeded from the approved
[design spec](superpowers/specs/2026-12-19-teilo-design.md) §6.3 and §9.1. Three layers:
in-process signals always on; vendor-neutral OpenTelemetry optional and no-op by default;
SigNoz as an optional self-hosted/Cloud backend.

## Always on (in-process only)

- `slog` structured logs (JSON in production, text in development), configured by
  `TEILO_LOG_LEVEL` and `TEILO_LOG_FORMAT`. Every record is passed through the allowlisting
  sanitising handler before it reaches stderr or the optional OTel log bridge; source paths are
  never added.
- Prometheus `/metrics`, `/healthz` (liveness) and `/readyz` (DB ping) on the main port.
- Nothing leaves the process. pprof is optional and bound only at `TEILO_ADMIN_ADDR` (unset
  means no admin listener).

## Optional OpenTelemetry

- OTel Go SDK instruments traces, metrics and logs (`otelpgx`, `otelslog`, direct OTel trace
  APIs), but tracer/meter/logger providers are **no-ops unless `TEILO_OTEL_OTLP_ENDPOINT` is
  set**. Self-hosters run the same binary and it constructs no exporters and opens no outbound
  observability connection.
- When set, OTLP/HTTP exports to any OpenTelemetry backend, e.g. SigNoz (self-hosted or Cloud)
  or any OTLP receiver. Exporter failures never affect requests: spans, logs and metrics use
  bounded asynchronous queues that drop on overflow, export timeouts are bounded, and exporter
  errors are swallowed by the global OTel error handler.
- W3C trace context (`traceparent` / `tracestate`) is extracted on incoming HTTP requests and
  injected on outbound Admin HTTP calls. W3C Baggage is deliberately not propagated: it is
  caller-supplied free-form data and could carry PII. Span attributes come from the same
  allowlist as logs (`obs.Attr` / `obs.SpanAttr`).
- **SigNoz optional profile (Phase 5):** `deploy/compose.observability.yml` (profile
  `observability`) is added in Phase 5 together with pinned image digests, the Collector
  configuration and dashboards; it is not present in the default Compose stack yet. The
  documented Collector configuration will delete/hash disallowed attributes (`transform` /
  `redaction` processors) before export, so SigNoz only receives the already-safe stream.

## What is instrumented

- **HTTP server spans** named by route template (`POST /v1/expenses/{id}`,
  `GET /join/{token}`, never raw paths, since `/join/{token}` and `/v1/invites/{token}` contain
  secrets). Attributes are limited to `route`, `method`, `status`, `duration_ms` and
  `request_id`; query strings, bodies, headers and client IPs are never recorded.
- **Database spans** from `otelpgx` with sanitised statements: PostgreSQL string literals
  (standard `'...'`, `''` escapes, `E'...'` escape strings and `$tag$...$tag$` dollar-quoted
  strings) are replaced with `'?'`, whitespace is collapsed, the text is bounded as valid
  UTF-8 and bind arguments are removed. Connection details and raw error text (which can
  include row values in constraint details) are never recorded; failures get an empty error
  status description.
- **Worker spans** for `notification_outbox` and `deletion` drain batches (`worker_job`,
  `duration_ms`) with safe attributes only; payloads, descriptions, tokens, emails, display
  names and group names are never included.
- **Outbound spans**: `fcm.send` client spans around each push delivery (`provider=fcm`,
  `worker_job`, `attempt`; the active span context is passed to the sender) and
  `admin.delete_user` client spans for Supabase Admin deletion (`provider=admin`, `method`,
  pseudonymous `user_id`, `status`), injecting `traceparent` on the outbound request. The
  Admin API secret and error response bodies are never recorded.
- **Metrics:** RED by route template + method + status, sync pull latency and batch size,
  change-log lag, outbox age/failures, DB pool usage, rate-limit hits and SSE connections.
  Labels are bounded enums or validated route templates only.

## PII rules (enforced in code + tests)

- Logs, span attributes, metric labels, error strings and `problem+json` must never contain
  emails, display names, tokens/JWTs, invite tokens, push tokens, descriptions, notes, comments
  or amounts.
- Request/response bodies and query strings are never recorded.
- Span attributes go through the allowlisting helper (`obs.Attr` / `obs.SpanAttr`); metric
  labels are bounded enums; routes are templates. A pseudonymous `user_id` is allowed. Client
  IP stays in memory for rate limiting and is not logged.
- Tests start a local in-memory OTLP/HTTP receiver, exercise HTTP + DB + worker/FCM/Admin
  paths, and scan captured log records, span attributes/events/status and metric labels for
  fixture secrets (email, display name, bearer/JWT, invite token, push token, description,
  note, comment, amount, raw `/join/<secret>` path and query string). They also verify the
  no-export default, W3C propagation, DB sanitisation edge cases and bounded-queue
  non-blocking behaviour when the exporter is slow or failing.
- Defence in depth: the SigNoz Collector configuration will also delete/hash disallowed
  attributes before they reach the backend.
- Telemetry export is off by default; there is no analytics, crash reporting or ads.

## Dashboards and docs (Phase 5)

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
