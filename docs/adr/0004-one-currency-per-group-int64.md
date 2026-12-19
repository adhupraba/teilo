# ADR-0004 — One currency per group and int64 minor units

## Status

Accepted — 2026-12-19

## Context

Expense splitting needs exact, auditable arithmetic across platforms and currencies with
different decimal exponents (JPY 0, USD/EUR 2, KWD/BHD 3, CLF 4). Floating point or SQL numeric
rounding in a ledger produces balances that do not sum to zero, and cross-currency conversion
introduces rates nobody actually transacted at. Teilo is a personal expense splitter across
groups; the owner decided on one currency per group with no exchange rates or conversion, and
PostgreSQL 19 as the database. Design spec §4, §5.1, §6.4, §6.6 and §13 capture these rules.

## Decision

- **One currency per group.** Each group chooses one active ISO 4217 currency at creation.
  Every expense, settlement and balance in the group uses that currency. There are no exchange
  rates and no conversion. The currency may change only while the group has no expense or
  settlement rows at all, including soft-deleted rows (`group_currency_locked` otherwise).
- **Integer minor units everywhere.** Every money value is stored and computed as an integer of
  minor units: `bigint` in PostgreSQL, `int64` in Go and 64-bit `int` in Dart. No `numeric`,
  `double precision` or floating point appears in any layer's money path. Amounts in JSON/OpenAPI
  are `amount_minor` as `integer` `int64`; database checks enforce positive payers/settlements and
  non-negative splits. The currency exponent only controls parsing and display.
- **Pinned currency fixture.** Currency metadata (exponent, name, symbol source) comes from
  `api/fixtures/currencies.json`, generated from Unicode CLDR at a recorded CLDR version,
  compiled into both Dart and Go and immutable per release. It is never fetched at runtime. Any
  future CLDR exponent change would ship as a data migration with an ADR.
- **Largest-remainder split allocation.** Given total `T` in minor units and non-negative integer
  weights `w_i` (not all zero), `base_i = floor(T * w_i / W)` and the remainder `r = T − Σ base_i`
  is allocated `+1` to the `r` members with the largest remainders `T * w_i mod W`, ties broken by
  ascending user id. Equal splits use unit weights, percentages use basis points (0–10000 summing
  to 10000), shares use integers 0–1,000,000, and exact splits use declared amounts that must sum
  to `T`. Participants' canonical `amount_minor` is stored; the server validates every
  transaction and rejects allocation mismatches (`allocation_mismatch`).
- **Deterministic balances.** Pairwise edges are allocated with a fixed ascending-user-id nested
  loop, settlements subtract from the matching edge, and `net(m) = Σ inflows − Σ outflows` sums to
  zero. Balances are never stored or sent by the server; every device runs the same pure function
  over the same rows, pinned by shared fixture vectors and property tests. Debt simplification is
  a deterministic per-group flag (default on) producing at most `n − 1` suggested transfers over
  the pairwise ledger.
- **No cross-currency aggregation.** UI money totals never add across groups/currencies; Friends
  shows one balance chip per currency, and Groups home uses currency-free counts only.

## Consequences

- Ledgers are exact and identical on all platforms and database engines; sums and balances are
  conserved by construction and easy to test with property tests and shared vectors.
- Per-expense currencies, travel conversion and converted summaries are out of scope; a group
  cannot change currency after its first expense or settlement (even a soft-deleted one).
- Money parsing/formatting must respect the currency's exponent and reject excess decimals, and
  UI work must avoid accidental cross-currency totals.
- A CLDR exponent change requires an explicit data migration and ADR rather than a runtime update.
- Fixture generation is a release-time step whose CLDR version must be recorded and stable.

## Alternatives considered

| Alternative | Why it was not chosen |
|---|---|
| Per-expense currency ledgers | More complexity, exchange-rate provider dependency, and ambiguous balances for a personal splitting app. |
| Convert at transaction date | Bakes in a rate the user never transacted at and adds historical-rate data and reporting complexity. |
| Floating-point or `numeric` money | Rounding drift and inconsistent behaviour across Go, Dart, JSON and SQL; integer minor units give exact, portable arithmetic. |

## Follow-ups

- Generate and check in `api/fixtures/currencies.json` at the recorded CLDR version, with the
  generator in `tools/`; document the process for a future exponent migration.
- Keep Dart and Go split/balance implementations pinned to shared ledger fixture vectors and
  property tests as implementation begins.
