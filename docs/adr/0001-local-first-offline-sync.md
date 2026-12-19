# ADR-0001 — Local-first offline sync

## Status

Accepted — 2026-12-19

## Context

Teilo is a mobile expense-splitting app that must feel instant and work honestly offline. Members
add, edit and delete expenses, settlements and comments from phones with unreliable connectivity.
Every device must show the same ledger once sync completes, and the server must remain the
authoritative validator for membership, versions and ledger invariants. The design spec (§4, §5.3,
§6.2, §6.5, §13) requires a sync model that can be implemented in Flutter with Drift/SQLite and a
Go/PostgreSQL server without introducing a general-purpose distributed-consistency system.

## Decision

Adopt a local-first architecture:

- **Local source of truth.** Drift/SQLite on the device is the source of truth the UI reads.
  Screens watch Drift queries through Riverpod providers; user writes commit to Drift in one
  transaction together with an `outbox` row, so changes appear immediately with a pending marker.
- **Outbox mutations.** Each pending entity change is one coalesced outbox row carrying the latest
  full state, `base_version`, `op_id`, `local_seq`, attempts and error data. Push drains
  sequentially in `local_seq` order and keeps the in-flight `op_id` so retries are idempotent;
  pull runs after push.
- **Cursor sync.** One integer cursor per user tracks the highest applied `change_log.seq`.
  `GET /v1/sync?cursor=N&limit=500` returns coalesced changes visible to active group members;
  bootstrap and per-group snapshots are consistent reads at one point in time. An expired cursor
  (`cursor_expired`) makes the client wipe and bootstrap.
- **Deterministic conflict policy.** The server wins. On a version conflict, validation rejection
  or membership rejection the outbox row is dropped, the server state is applied and a
  non-blocking notice names the actor where known. The rejected payload is discarded, never stored
  or shown again; there is no automatic field merge. Rejected mutations are never cached by the
  idempotency store and retry under a fresh key. Deleting an already-deleted entity succeeds.
- **Triggers.** Post-mutation, connectivity regained, app resume, FCM data message, SSE cursor
  event and manual Sync now; a 30 s foreground fallback poll runs only while SSE is disconnected.
- **Leaving a group.** When the caller's own `group_member` delete row arrives, the group becomes
  read-only local history under Left groups and no further rows are pulled or pushed for it.

## Consequences

- The app is fast and offline edits are real, not deferred UI illusions; pending markers make
  sync state explicit.
- The team owns a sync engine, Drift schema snapshots and migration tests, outbox coalescing and
  conflict notices on the client, plus bootstrap, snapshot, change-log visibility and pruning
  rules on the server.
- History and balances are computed deterministically from the same server-validated rows on every
  device; there is no server-side balance state to drift.
- Support burden includes explaining rejected-edit notices (the only trace of a discarded local
  edit) and handling wiped-and-rebootstrapped devices after cursor expiry.
- Verification requires shared fixtures and tests for coalescing, idempotent retries, conflict
  handling, membership visibility on leave, and cursor expiry.

## Alternatives considered

| Alternative | Why it was not chosen |
|---|---|
| Network-first with a local cache | Reads wait on the network, and offline edits cannot be represented honestly; the offline experience degrades exactly when it matters. |
| CRDT sync | Heavy machinery and metadata for a centrally validated ledger where the server must enforce membership, currency and split invariants and a single linear `change_log` is sufficient. |
| Automatic field merge on conflict | Creates surprising hybrid edits and complicates ledger integrity; the owner chose a server-wins notice-only policy. |

## Follow-ups

- Verify Drift background-isolate behaviour and native-asset bundling at implementation.
- Keep the sync protocol, cursor and conflict rules aligned with
  [docs/architecture.md](../architecture.md) and the design spec §6.5 as implementation proceeds.
