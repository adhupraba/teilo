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

## Sources

- [Design spec](superpowers/specs/2026-12-19-teilo-design.md) (status and review log).
- [Roadmap](roadmap.md).
