# Glossary

Shared domain and engineering terms for Teilo, seeded from the
[design spec](superpowers/specs/2026-12-19-teilo-design.md).

| Term | Meaning |
|---|---|
| **Group** | The unit of sharing and currency: a name, icon, colour, one ISO 4217 currency and `simplify debts` flag, with members. A group has exactly one currency; nothing is converted. |
| **Member** | A user's membership in a group (`group_members`), with role `owner` or `member`, a mute flag, `joined_at` and nullable `left_at`. Rows are never hard-deleted so history stays intact. |
| **Expense** | A cost in a group's currency: description, integer `amount_minor`, currency, category, date, optional notes, one or more payers, split mode and participants. |
| **Settlement** | A recorded payment from one active member to another in the group currency, reducing pairwise edges; editable/deletable with version checks. |
| **Share** | A split mode input (integer units 0–1,000,000) allocated proportionally using the largest-remainder method. Also used loosely for a participant's allocated `amount_minor` in a split. |
| **Basis point** | One hundredth of a percentage point (0–10000 sums to 100 percent), stored in `expense_splits.input_value` for percentage splits. |
| **Minor units** | Integer representation of money (`int64` / `bigint`): e.g. USD $12.34 → `1234`; exponent comes from the pinned CLDR currency fixture. Never floats or `numeric`. |
| **Cursor** | One integer per user — the highest `change_log.seq` whose changes the device has applied; used by `GET /v1/sync?cursor=N`. |
| **change_log** | Append-only server table (`seq` identity, `group_id`, entity type/id, op, version, actor) that drives sync pulls; entity payloads are read from current state, not stored in the log. Pruned after retention (default 90 days), advancing `pruned_before_seq`. |
| **Outbox** | Client table with one row per pending entity change (latest payload, `base_version`, `op_id`, `local_seq`, attempts/backoff) drained sequentially by the sync controller; also used for the server `notification_outbox` job queue. |
| **Activity** | Immutable server event log (actor + payload) for the feed, per-group filter and per-expense history; never pruned. |
| **Pairwise edge** | Integer `s → p` debt direction computed deterministically from expenses and settlements; friend balances and history always use pairwise edges. |
| **Simplify debts** | Per-group flag (default on) using greedy matching of net debtor/creditor positions to suggest at most n−1 transfers; the underlying ledger stays pairwise. |
| **Version / base_version** | Optimistic-concurrency counter per synced entity; state-replacement mutations send `base_version` and mismatch returns 409 `conflict_version`. |
| **Idempotency-Key** | UUIDv7 header required on every mutation; scoped to `(user_id, key)` and bound to method + route template; committed 2xx outcomes replay for 24 h. |
| **Left group** | A group the caller left or was removed from: read-only under Account → Left groups, excluded from home/friends/activity, no further pulls or pushes. |

## Sources

- [Design spec](superpowers/specs/2026-12-19-teilo-design.md) §5, §6.4–§6.7, §9.1.
- [Architecture overview](architecture.md)
