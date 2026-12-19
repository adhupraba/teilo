PYTHON ?= python3
GO ?= go
FLUTTER ?= flutter

.DEFAULT_GOAL := help

.PHONY: help check api-lint api-generate tool-test docs-check pii-check sync-fixtures \
	sync-fixtures-check server-dev server-test server-lint app-run app-test \
	app-analyze e2e

help:
	@echo "Teilo development tasks:"
	@echo "  make check              Run tool tests, API lint, fixture sync check, docs and PII checks"
	@echo "  make tool-test          Run Python tool unit tests"
	@echo "  make api-lint           Lint api/openapi.yaml with Vacuum"
	@echo "  make api-generate       Generate the Go strict server from api/openapi.yaml"
	@echo "  make docs-check         Check required docs and Markdown links"
	@echo "  make pii-check          Scan git-tracked files for personal data"
	@echo "  make sync-fixtures      Copy canonical fixtures to server and app"
	@echo "  make sync-fixtures-check  Verify synced fixtures are current"
	@echo "  make server-dev         Run the Go API server (available in Phase 2)"
	@echo "  make server-test        Run Go server tests (available in Phase 2)"
	@echo "  make server-lint        Lint Go server code (available in Phase 2)"
	@echo "  make app-run            Run the Flutter app (available in Phase 3)"
	@echo "  make app-test           Run Flutter app tests (available in Phase 3)"
	@echo "  make app-analyze        Analyze Flutter app code (available in Phase 3)"
	@echo "  make e2e                Run end-to-end tests (available in Phase 5)"

tool-test:
	python3 -m unittest discover -s tools/tests

api-lint:
	go run github.com/daveshanley/vacuum@v0.43.2 lint api/openapi.yaml

api-generate:
	go run github.com/oapi-codegen/oapi-codegen/v2/cmd/oapi-codegen@v2.9.0 -config api/oapi-codegen.yaml api/openapi.yaml

docs-check:
	$(PYTHON) tools/check_docs.py

pii-check:
	$(PYTHON) tools/check_pii.py --files $$(git ls-files)

sync-fixtures:
	$(PYTHON) tools/sync_fixtures.py

sync-fixtures-check:
	python3 tools/sync_fixtures.py --check

check: tool-test api-lint sync-fixtures-check docs-check pii-check

server-dev:
	@echo "error: server-dev is not available yet; server/ arrives in Phase 2" >&2; exit 1

server-test:
	cd server && $(GO) test ./...

server-lint:
	@cd server && unformatted=$$(gofmt -l .); if [ -n "$$unformatted" ]; then echo "gofmt needed for:" >&2; echo "$$unformatted" >&2; exit 1; fi
	cd server && $(GO) vet ./...

app-run:
	@echo "error: app-run is not available yet; app/ implementation arrives in Phase 3" >&2; exit 1

app-test:
	@echo "error: app-test is not available yet; app/ implementation arrives in Phase 3" >&2; exit 1

app-analyze:
	@echo "error: app-analyze is not available yet; app/ implementation arrives in Phase 3" >&2; exit 1

e2e:
	@echo "error: e2e is not available yet; end-to-end tests arrive in Phase 5" >&2; exit 1
