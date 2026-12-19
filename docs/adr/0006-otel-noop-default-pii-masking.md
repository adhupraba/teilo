# ADR-0006 — OpenTelemetry no-op by default with PII masking

## Status

Accepted — 2026-12-19

## Context

Teilo is open source and self-hostable, often by a single person. Observability must not add an
always-on outbound connection, a paid vendor dependency or the risk of leaking personal data from
logs or traces. At the same time operators and the hosted deployment need structured logs,
metrics and optional traces, and the owner requires vendor-neutral OpenTelemetry with PII masked
everywhere and SigNoz documented as an optional backend. Design spec §4, §6.3, §9 and §13 capture
these constraints.

## Decision

- **Always-on in-process layer.** `slog` structured logs (JSON in production, text in dev),
  Prometheus `/metrics`, `/healthz` liveness and `/readyz` readiness run in-process on the main
  port. Nothing leaves the process. pprof is optional and bound only at `TEILO_ADMIN_ADDR` (unset
  means no admin listener). HTTP details such as `/metrics` and admin binding are documented in
  `docs/observability.md`.
- **OpenTelemetry is vendor-neutral and opt-in.** The OTel Go SDK instruments traces, metrics
  and logs (`otelhttp`, `otelpgx`, `otelslog`), but all providers are no-ops unless
  `TEILO_OTEL_OTLP_ENDPOINT` is set. When set, OTLP/HTTP exports to any receiver: SigNoz
  (self-hosted or Cloud, documented as the optional backend) or Grafana/Collector/etc. An optional
  `deploy/compose.observability.yml` profile can start self-hosted SigNoz with Collector filters;
  the default Compose stack excludes it. Exporter failures use bounded queues, drop on full and
  export asynchronously so they never affect requests.
- **PII allowlist enforced in code and tests.** Logs, span attributes, metric labels, error
  strings and `problem+json` must never contain emails, display names, tokens/JWTs, invite tokens,
  push tokens, descriptions, notes, comments or amounts. Request/response bodies and query strings
  are never recorded. Span attributes pass through an allowlisting helper (`obs.Attr`), metric
  labels are bounded enums, spans are named by route template (never raw paths such as
  `/join/{token}` or `/v1/invites/{token}`), DB spans carry sanitised statements without arguments,
  a pseudonymous `user_id` is allowed, and client IP stays in memory for rate limiting and is not
  logged. Unit tests scan captured log and span data for fixture secrets.
- **Defence in depth.** The documented Collector configuration for the SigNoz profile deletes or
  hashes disallowed attributes with `transform`/`redaction` processors before export, so the
  backend receives only the already-safe stream.
- **What is instrumented.** Route-templated server spans, sanitised DB spans, W3C trace context
  in/out, worker job spans and FCM/Admin API spans; RED metrics by route and status, sync pull
  latency/batch size, change-log lag, outbox age/failures, DB pool usage, rate-limit hits and SSE
  connections.

## Consequences

- Self-hosters get the same binary with zero outbound observability traffic and no vendor lock-in;
  data stays local by default.
- Operators can enable OTLP export with one environment variable and point it at SigNoz or any
  OpenTelemetry backend.
- Developers must route telemetry through allowlisted helpers and bounded enums; ad-hoc logging or
  automatic URL/body capture is disallowed and guarded by tests.
- Additional OTel SDK/contrib dependencies ship in the binary but are inert and cheap unless
  configured; exporter behaviour must remain bounded and non-blocking.
- Hosted deployments need a documented observability profile and Collector filters separate from
  the default stack.

## Alternatives considered

| Alternative | Why it was not chosen |
|---|---|
| Always-on hosted APM | Fails self-hosters, costs money and violates the free-services/self-hosting constraints. |
| Proprietary SDKs | Vendor lock-in and inconsistent self-hosted behaviour; OpenTelemetry keeps the instrumented API neutral. |
| SDK auto-instrumentation defaults | Leak URLs, tokens, bodies and arguments by default; explicit allowlisting and route templates are required. |
| Always-on OTel export | Opens an outbound connection from every self-hosted binary and adds background traffic; opt-in export keeps the default clean. |

## Follow-ups

- Implement `obs.Attr` and route-template naming with secret-scanning tests early in server work.
- Document the SigNoz self-hosted profile, Collector redaction config and dashboards in
  `docs/observability.md`; verify exporter non-blocking behaviour under failure.
