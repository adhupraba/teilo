# Performance testing

Performance budgets and reference devices seeded from the approved
[design spec](../superpowers/specs/2026-12-19-teilo-design.md) §8.4 and §7.1. Measurement
methods, scenarios and exact commands are filled in during Phase 5; deterministic checks
(integration-test timings, query plans) run in CI, and the rest is a manual profile pass.

## Reference devices

- **Android:** Pixel 7a-class phone at 60 Hz.
- **iPhone:** iPhone 14 Pro-class at 120 Hz ProMotion.
- Emulators are used only for functional tests (including the Patrol smoke flow), not for
  performance budgets.

## Budgets

### App

- Cold start to interactive ≤ 2.0 s on the reference Android device (warm OS); resume ≤ 400 ms.
- Every core screen renders from local data on the first frame after navigation.
- Saving an entity commits to the local DB within one frame and syncs asynchronously.
- < 1 % dropped frames while scrolling a synthetic 5,000-expense group.
- Transitions 180–320 ms per motion tokens.
- Frame budget: build ≤ 8 ms and raster ≤ 8 ms at 60 Hz (≤ 8 ms total headroom at 120 Hz).
- arm64 release download target ≤ 30 MB — **[Call]** confirm after first build.

### Server

- p95 ≤ 100 ms for mutations and ≤ 150 ms for `GET /v1/sync` with 10,000 change rows in a local
  benchmark.
- Every hot query asserted to use its index (`EXPLAIN` test/benchmark).
- Steady memory under a scripted load run.

## Measurement plan (placeholders to fill in Phase 5)

- **App frame timing:** Patrol `IntegrationTestWidgetsFlutterBinding.traceAction` around
  expense-add → row-insert and group-open flows (golden frames at t=0/0.5/1 via `alchemist`);
  timeline capture recorded here.
  - Command: `TBD (Phase 5)`
- **App startup/resume and scroll jank:** profile-mode run on the named reference devices with a
  synthetic 5,000-expense group; record cold start, resume and dropped-frame percentage.
  - Command: `TBD (Phase 5)`
- **Release size:** measure arm64 release artifact.
  - Command: `TBD (Phase 5)`
- **Server benchmarks:** local benchmark for mutations and sync pull with 10,000 change rows;
  `EXPLAIN` assertions for hot queries; scripted load run for memory.
  - Command: `TBD (Phase 5)`

## Related docs

- [Testing strategy](strategy.md)
- [UI specification](../design/ui-spec.md) §10
- [Theme tokens](../design/theme-tokens.md) (motion durations/curves)

## Sources

- [Design spec](../superpowers/specs/2026-12-19-teilo-design.md) §8.4, §7.1.
- [UI specification](../design/ui-spec.md) §10.
