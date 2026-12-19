# Privacy

Privacy stance seeded from the approved [design spec](superpowers/specs/2026-12-19-teilo-design.md)
§9.1, §5.1 and §6.3. No telemetry, no analytics, no ads, no personal data in the repository.

## Collected data

- **Profile and identity:** email (from the Supabase identity), display name, avatar colour,
  locale and notification preferences. The Go server never handles passwords or auth email
  tokens.
- **Devices:** platform and push token, keyed by an app-generated installation id; removed on
  sign-out.
- **Financial records entered by users:** groups, memberships, invites, expenses (with payers
  and splits), settlements, comments and activity. No contacts, location data, analytics or
  advertising data are collected.
- Auth emails are sent by Supabase (custom SMTP configured by the operator); the server sends
  no email.
- Tokens live in Keychain / Keystore on device. The local SQLite database stays in the app
  sandbox and is not encrypted at rest in v1.
- Demo data and repository fixtures are synthetic (`@example.com` only); no personal data is
  committed.

## Account deletion and anonymisation

- Delete account is available in-app and is irreversible. In one transaction the server
  anonymises the profile to "Deleted user", clears the email, removes devices and preferences,
  keeps historical expenses and memberships so other members' ledgers stay correct, and writes
  an `account_deletion_jobs` row.
- The worker deletes the Supabase identity through the Admin API with retries and backoff
  (404 counts as done). Because the profile is anonymised in the delete request's own
  transaction, a delayed Supabase identity delete is harmless.
- Sign-out best-effort unregisters the device and wipes the local database, outbox included;
  if unsynced changes remain, the user is shown the count and chooses Sync now, discard or
  cancel.

## Telemetry and logs

- **No telemetry by default.** OpenTelemetry is a no-op unless the operator sets
  `TEILO_OTEL_OTLP_ENDPOINT`; self-hosters open no outbound observability connection.
- Logs, spans, metric labels, error strings and `problem+json` never contain emails, display
  names, tokens/JWTs, invite tokens, push tokens, descriptions, notes, comments or amounts.
  Request/response bodies and query strings are never recorded. See
  [observability.md](observability.md) for the allowlist rules.
- There is no crash reporting, analytics SDK or advertising SDK.

## Retention

- **Change log:** 90 days by default (`TEILO_CHANGE_LOG_RETENTION_DAYS`), pruned daily; pruning
  advances `sync_meta.pruned_before_seq` and a cursor older than that receives 410
  `cursor_expired` and re-bootstraps.
- **Activity:** never pruned — the server keeps all events so old expenses retain their
  timeline.
- **Idempotency keys:** 24 h (only committed 2xx outcomes stored, then cleaned up).
- Expired invites are cleaned up daily; `accounts`/deletion jobs complete once the Supabase
  identity is deleted.
- The server keeps provider-neutral state (`TEILO_DATABASE_URL`, JWKS verification); the
  hosted free topology uses Neon Free PostgreSQL and Supabase Auth.

## Related docs

- [Observability](observability.md)
- [Architecture overview](architecture.md)
- [Self-hosting](self-hosting.md)
- [Design spec](superpowers/specs/2026-12-19-teilo-design.md) §9

## Sources

- [Design spec](superpowers/specs/2026-12-19-teilo-design.md) §5.1, §6.3, §6.4, §9.1, §10.3.
