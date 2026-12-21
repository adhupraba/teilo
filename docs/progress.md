# Progress log

Dated record of milestones and decisions. Newest entries are appended below.

## 2026-12-19

- Design approved; Phase 0 in progress.
- 2026-12-19 — design source (Kern Glass, groups-first) approved by the owner.
- Phase 0 repository foundation complete and merged to `main` (13 commits through `91442da`); repository created at `github.com/adhupraba/teilo`, Go module `github.com/adhupraba/teilo/server`.
- Repository-level settings not expressible in `.github/rulesets/main.json` (squash merge only, linear history, delete head branch) remain to be applied in GitHub repository settings by the owner.
- Phase 2 server core complete on `phase-2-server-core`: Tasks 1–22 complete (all server features, observability instrumentation and PII span/log tests, and server CI gates, lint config and coverage enforcement).

## 2026-12-20

- Phase 2 final-review and round 1 independent-review fix waves completed on `phase-2-server-core`: transaction lock-order deadlock fixes, pruned sync cursor floor, deleted-account auth gate and idempotency PII purge, group/invite membership locking, device token serialization, consistent repeatable-read pull snapshot, bounded FCM send timeout, Dependabot server Dockerfile coverage and refreshed completion docs, with regression tests.
- Phase 3 app foundation started on `phase-3-app-foundation`: Task 1 scaffolded the Flutter app (`app.teilo`, pinned dependencies, bundled OFL fonts, ARB localization, brandmark launcher icons and splash, l10n and analysis config).
- Phase 3 app foundation complete on `phase-3-app-foundation`: Tasks 1–15 delivered Kern Glass tokens, motion, components and committed goldens; Drift schema v1 snapshots and migrations; pure Dart money and ledger domains with shared fixtures; typed Dio API client; auth gateway and boot/config; outbox, push/pull/bootstrap/sync engine with conflict policy, SSE and fallback polling; go_router shell with iOS/Android navigation and deep links; scripted API server and integration test harness; and real app CI gates (`gate/app` Linux checks plus macOS `gate/app-ios` iOS no-codesign build). Added `tools/check_app_coverage.py` (100 % on money/ledger/`sync_policy.dart`, ≥ 85 % overall `lib/`, excluding generated/l10n files), `tools/check_app_licences.py` (allowlist plus font OFL/Lucide ISC checks and deterministic bundled `app/assets/third_party_notices.json`), and the full `make app-*` gate set.
- Phase 3 final-review fix wave on `phase-3-app-foundation`: Android release main manifest now declares `INTERNET` with debug-only loopback cleartext network security; push draining enforces strict `localSeq` head-of-line ordering on transient/rate-limited failures and applies success responses plus outbox updates in one Drift transaction; server/auth URL normalization requires HTTPS except loopback development hosts; terminal snapshot failures clear `resync_group_ids` and reconcile absent or rejected local groups instead of retrying forever.

## 2026-12-22

- Phase 4 Task 15 feature integration pass completed on `phase-4-task-15-integration`: end-to-end real-Drift and `ScriptedApiServer` flows cover offline create/update/delete/comment/payment/settings durability across restart and reconnect, two-client conflict, validation and membership rejections, live left-group read-only propagation across Groups/Friends/Activity/Left groups, invite deep-link sign-in/join and link persistence, and settle-all with simplify toggles; rejection notices now publish after snapshot restore and pull ignores changes for locally left groups.
- Phase 4 Task 16 feature golden, ARB completeness and route/deep-link sweep completed on `phase-4-task-16-sweep`: added `test/design/screen_goldens_test.dart` (manifest covers every screen/state in the Task 16 brief, all 236 feature goldens across iOS/Android, 200% text-scale variants for key list/detail screens, reduced-motion golden-call enforcement scoped to loops/companions, and manifest-to-goldenTest name validation), `test/l10n/arb_completeness_test.dart` + `copy_fixture.dart` (analyzer-based hardcoded-copy scan with self-test and stale-allowlist check, bidirectional full-catalogue copy fixture covering all 690 ARB keys with per-screen source-scope validation, exact ARB usage/unused-key enforcement, ICU plural/placeholder validation, typed notice-to-ARB mapping; removed unused `authCallbackTitle`), and `test/app/route_sweep_test.dart` (every §9.1 route/deep-link, auth redirects, signed-in destinations and edge targets; fixed same-route expired-query updates on Check email and Reset password). Added pinned `analyzer` dev dependency matching the lockfile; Phase 4 app-features tasks 1–16 implemented on their task branches (Task 16 awaiting merge on `phase-4-task-16-sweep`).
- Phase 4 app-features work is implementation-complete pending Task 16 merge: the app feature suite runs against real Drift/scripted backend fixtures, final screen goldens and route/ARB completeness checks pass, and no approved-design-source screens remain as placeholders. Phase 5 hardens accessibility, localisation and release.

## Sources

- [Design spec](superpowers/specs/2026-12-19-teilo-design.md) (status and review log).
- [Roadmap](roadmap.md).
