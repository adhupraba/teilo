# ADR-0008 — Notification-driven worker and SSE wake-ups

## Status

Accepted — 2026-12-19

## Context

Teilo runs an in-process worker for notification delivery and account-deletion retries, and
supports live updates for open apps. The recommended free hosted database, Neon Free, scales
compute to zero after about five minutes idle, and a suspended compute cannot be woken by a
`LISTEN/NOTIFY` notification. Any background timer that polls the database would keep compute
awake, consuming free CU-hours and defeating scale-to-zero. The foreground client must also stay
reasonably fresh without keeping the database busy. Design spec §4, §6.3, §6.5 and §13 record the
owner decisions that the worker be notification-driven with lazy listener re-arm and no idle DB
tickers, with a 30 s foreground fallback poll only while SSE is disconnected.

## Decision

- **Notification-driven in-process worker.** The same Go binary runs the worker (`serve` includes
  it; `TEILO_WORKER_ENABLED=false` disables). A dedicated Postgres LISTEN session on `teilo_jobs`
  wakes it when a write commits (`pg_notify` inside the write transaction, delivered on commit).
  It claims notification-outbox rows and due `account_deletion_jobs` using
  `FOR UPDATE SKIP LOCKED` and drains until empty, retrying transient failures with backoff via
  `available_at` and deleting devices on invalid tokens. Push senders sit behind a `PushSender`
  interface with FCM first; push is optional if credentials are absent.
- **No idle periodic DB queries.** Idempotency-key cleanup (hourly), change-log pruning (daily,
  retention 90 days default), expired-invite cleanup (daily) and due deletion retries are swept
  opportunistically on the first request or notification after their interval has elapsed, when a
  request has already woken the database — never by a timer that would keep the database awake.
  An integration test with a fake clock asserts no SQL is issued while idle.
- **Lazy listener re-arm.** Because Neon Free scales compute to zero and drops LISTEN sessions, the
  listener re-arms lazily when the next request wakes the database — never in a background
  reconnect loop, since each reconnect attempt would itself wake the compute. The process handling
  the waking request also kicks its own SSE hub and worker in-process after commit; `pg_notify`
  covers other instances. Account anonymisation happens in the deletion request's own transaction,
  so a delayed Supabase identity delete is harmless.
- **SSE cursor wake-ups.** `GET /v1/sync/watch` is an authenticated stream. One dedicated
  Postgres LISTEN connection per instance receives `teilo_changes` notifications carrying the seq
  and affected group ids. The hub wakes each connected user who is an active member of any affected
  group at most once per notification batch with `event: cursor` and `data: {"seq": N}` (cursor
  only — no entity data). Heartbeat comments every 25 seconds are written in-process without DB
  access; the listener follows the lazy re-arm rule. Clients reconnect with backoff and work
  unchanged without SSE.
- **Fallback only while disconnected.** The client's 30 s foreground fallback poll runs only while
  its SSE stream is not connected (for example through buffering proxies or older servers). With
  SSE connected, an open app issues no recurring database queries. Push, SSE and FCM only wake the
  sync engine; sync is always what fetches and applies changes.

## Consequences

- An idle hosted deployment can scale compute to zero safely; requests wake the database and
  re-arm listeners/process work in-process without a reconnect storm.
- Notification delivery and housekeeping depend on traffic-driven opportunities; a completely
  idle server does no work until the next request, which is acceptable because there is nothing
  time-critical beyond retries and cleanup intervals.
- Multiple instances coordinate through Postgres locks and `pg_notify`, with each instance's
  listener and hub deduping wake-ups per user; this requires careful integration tests of claiming
  and batch dedupe.
- The SSE stream must handle heartbeats, backoff, membership visibility and auth without leaking
  entity data or secrets; it is in scope for the first release in the last phase and is optional to
  clients because sync works without it.
- Time-dependent behaviour requires a fake clock in tests to prove no idle SQL.

## Alternatives considered

| Alternative | Why it was not chosen |
|---|---|
| Idle polling worker/cleanup timers | Periodic DB queries keep Neon compute awake, break scale-to-zero and waste free CU-hours. |
| Background SSE/listener reconnect loop | Each reconnect attempt wakes a suspended compute; lazy re-arm on real requests avoids the loop and is simpler. |
| FCM or SSE carrying entity payloads | Duplicates sync/conflict logic and widens the trust boundary; cursor-only wake-ups let one sync protocol stay authoritative. |
| Always-on foreground polling | Unnecessary DB queries while a live SSE connection is present; fallback polling only while disconnected keeps idle cost low. |

## Follow-ups

- Add the fake-clock integration test proving zero idle SQL and tests for batch wake-up dedupe
  and lazy re-arm across instances.
- Verify Neon LISTEN behaviour and compute wake latency under the free topology at implementation.
