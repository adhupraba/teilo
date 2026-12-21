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

## Sources

- [Design spec](superpowers/specs/2026-12-19-teilo-design.md) (status and review log).
- [Roadmap](roadmap.md).
