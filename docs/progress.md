# Progress log

Dated record of milestones and decisions. Newest entries are appended below.

## 2026-12-19

- Design approved; Phase 0 in progress.
- 2026-12-19 — design source (Kern Glass, groups-first) approved by the owner.
- Phase 0 repository foundation complete and merged to `main` (13 commits through `91442da`); repository created at `github.com/adhupraba/teilo`, Go module `github.com/adhupraba/teilo/server`.
- Repository-level settings not expressible in `.github/rulesets/main.json` (squash merge only, linear history, delete head branch) remain to be applied in GitHub repository settings by the owner.
- Phase 2 server core in progress on `phase-2-server-core`: Tasks 1–20 complete (config/CLI, observability, schema/sqlc store, money, auth, OpenAPI/HTTP foundation, idempotency/accounts, groups, members, invites/public links, expenses, settlements/comments, activity read, sync pull, bootstrap/snapshot, SSE hub and listeners, rate limiting, notification worker, maintenance sweeps, CLI wiring with graceful shutdown, admin server, Docker/compose); Task 21 (observability instrumentation and PII span/log tests) in progress.

## Sources

- [Design spec](superpowers/specs/2026-12-19-teilo-design.md) (status and review log).
- [Roadmap](roadmap.md).
