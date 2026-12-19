# Self-hosting

Self-hosting overview seeded from the approved
[design spec](superpowers/specs/2026-12-19-teilo-design.md) §3, §6.3 and §10. Exact setup
commands are filled in during Phase 5.

## Shape

- **One Go binary + PostgreSQL 19.** The `teilo` binary provides `serve` (HTTP API + worker + SSE
  hub), `migrate up|down|status|create` and `version`. PostgreSQL 19 is the only stateful
  dependency; there is no Redis or message broker.
- **Supabase Auth is external** (managed cloud or self-hosted Supabase). The Go server verifies
  Supabase JWTs against the project's JWKS and never handles passwords or auth email tokens.
  Auth emails are sent by Supabase (custom SMTP configured on the Supabase side).
- **Push is optional at runtime:** FCM credentials unset means the server runs with push
  disabled; clients still sync via the other triggers.
- **Docker Compose reference:** `deploy/docker-compose.yml` runs `postgres` (`postgres:19`,
  healthcheck), a one-shot `migrate` (`teilo migrate up`), then `api` (port 8080), with a named
  volume. Supabase Auth is external. `deploy/.env.example` explains every value.
- **Hosted free topology:** Neon Free PostgreSQL (`TEILO_DATABASE_URL`, sslmode=require,
  autoscaling capped at 0.25 CU) + a free Supabase project for Auth. The server stays
  provider-neutral; Supabase Postgres, Neon and Docker are interchangeable for the database.
- **Optional observability profile:** `deploy/compose.observability.yml` starts self-hosted
  SigNoz; the default stack does not include it. See [observability.md](observability.md).
- **HTTPS:** a reverse proxy terminates TLS; the server speaks plain HTTP internally. Require
  HTTPS when self-hosting.
- **App pointing:** the app reads `GET /v1/config` (`auth.url`, `auth.publishable_key`, limits)
  and offers a quiet Server address entry so unmodified builds can target another server.

## Configuration (env names)

All env vars use the `TEILO_*` names from design spec §6.3; `deploy/.env.example` lists them:

`TEILO_ADDR`, `TEILO_DATABASE_URL`, `TEILO_PUBLIC_URL`, `TEILO_AUTH_ISSUER`,
`TEILO_AUTH_JWKS_URL`, `TEILO_AUTH_AUDIENCE`, `TEILO_SUPABASE_URL`,
`TEILO_SUPABASE_PUBLISHABLE_KEY`, `TEILO_SUPABASE_SECRET_KEY`, `TEILO_FCM_CREDENTIALS_FILE`,
`TEILO_WORKER_ENABLED`, `TEILO_LOG_LEVEL`, `TEILO_LOG_FORMAT`, `TEILO_ADMIN_ADDR`,
`TEILO_RATE_LIMIT_DEFAULT`, `TEILO_RATE_LIMIT_MUTATIONS`, `TEILO_RATE_LIMIT_INVITE_ACCEPT`,
`TEILO_RATE_LIMIT_CONFIG`, `TEILO_CHANGE_LOG_RETENTION_DAYS`, `TEILO_TRUSTED_PROXY_HEADERS`,
`TEILO_OTEL_OTLP_ENDPOINT`, `TEILO_ANDROID_PACKAGE_NAME`,
`TEILO_ANDROID_SHA256_CERT_FINGERPRINT`, `TEILO_IOS_BUNDLE_ID`, `TEILO_IOS_TEAM_ID`.

`serve` requires the database, public URL, auth and Supabase values; `migrate` requires only
`TEILO_DATABASE_URL`. `TEILO_OTEL_OTLP_ENDPOINT` unset keeps OpenTelemetry a no-op.

## Setup commands (placeholders for Phase 5)

- Quick start (Compose):
  - `TBD (Phase 5)`
- Migrations:
  - `TBD (Phase 5)`
- Local development / Make targets:
  - `TBD (Phase 5)`
- Supabase project configuration (auth URLs, SMTP, redirect/deep links) and FCM setup:
  - `TBD (Phase 5)`

## Related docs

- [Architecture overview](architecture.md)
- [Observability](observability.md)
- [Privacy](privacy.md)
- [Testing strategy](testing/strategy.md)

## Sources

- [Design spec](superpowers/specs/2026-12-19-teilo-design.md) §3, §6.3, §9.2, §10.1 (Phase 5).
