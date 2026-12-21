PYTHON ?= python3
GO ?= go
FLUTTER ?= flutter
TEILO_TEST_POSTGRES_IMAGE ?= postgres:19

.DEFAULT_GOAL := help

.PHONY: help check api-lint api-generate tool-test docs-check pii-check sync-fixtures \
	sync-fixtures-check server-dev server-generate server-test server-lint server-cover \
	server-security server-licences server-build server-drift app-run app-get \
	app-format app-analyze app-generate app-test app-test-clean app-goldens app-build-android \
	app-build-ios app-drift-check app-licence-check e2e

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
	@echo "  make server-generate    Run sqlc and oapi-codegen"
	@echo "  make server-drift       Regenerate code, lint the contract and fail on drift"
	@echo "  make server-test        Run Go server tests with the race detector"
	@echo "  make server-lint        Check formatting, vet, golangci-lint and print calls"
	@echo "  make server-cover       Enforce server coverage gates (internal >= 90%, money 100%)"
	@echo "  make server-security    Run govulncheck and gosec"
	@echo "  make server-licences    Check dependency licences against the allowlist"
	@echo "  make server-build       Build all Go server packages"
	@echo "  make app-run            Run the Flutter app"
	@echo "  make app-get            Fetch Flutter app dependencies"
	@echo "  make app-format         Check Flutter app formatting"
	@echo "  make app-analyze        Analyze Flutter app code"
	@echo "  make app-generate       Regenerate build_runner output and localizations"
	@echo "  make app-test           Run Flutter app tests with coverage gates (memory-capped runner)"
	@echo "  make app-test-clean     Stop leaked Flutter test scopes from timed-out runs"
	@echo "  make app-goldens        Verify committed Flutter golden tests"
	@echo "  make app-build-android  Build Android debug and release APKs"
	@echo "  make app-build-ios      Build iOS without codesigning (macOS only)"
	@echo "  make app-drift-check    Regenerate app code and fail on drift"
	@echo "  make app-licence-check  Check app licences and notices are current"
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

server-generate:
	cd server && if command -v sqlc >/dev/null 2>&1; then sqlc generate; else $(GO) run github.com/sqlc-dev/sqlc/cmd/sqlc@v1.31.1 generate; fi
	if command -v oapi-codegen >/dev/null 2>&1; then oapi-codegen -config api/oapi-codegen.yaml api/openapi.yaml; else $(GO) run github.com/oapi-codegen/oapi-codegen/v2/cmd/oapi-codegen@v2.9.0 -config api/oapi-codegen.yaml api/openapi.yaml; fi

server-drift: server-generate
	if command -v vacuum >/dev/null 2>&1; then vacuum lint api/openapi.yaml; else $(GO) run github.com/daveshanley/vacuum@v0.43.2 lint api/openapi.yaml; fi
	git diff --exit-code -- server/internal/store server/internal/httpapi/openapi.gen.go

server-test:
	cd server && TEILO_TEST_POSTGRES_IMAGE="$(TEILO_TEST_POSTGRES_IMAGE)" $(GO) test -race ./...

server-lint:
	@cd server && unformatted=$$(gofmt -l .); if [ -n "$$unformatted" ]; then echo "gofmt needed for:" >&2; echo "$$unformatted" >&2; exit 1; fi
	cd server && $(GO) vet ./...
	cd server && if command -v golangci-lint >/dev/null 2>&1; then golangci-lint run ./...; else $(GO) run github.com/golangci/golangci-lint/v2/cmd/golangci-lint@v2.16.0 run ./...; fi
	cd server && if command -v golangci-lint >/dev/null 2>&1; then golangci-lint fmt --diff; else $(GO) run github.com/golangci/golangci-lint/v2/cmd/golangci-lint@v2.16.0 fmt --diff; fi
	python3 tools/check_go_prints.py server/internal

server-cover:
	mkdir -p server/coverage
	cd server && TEILO_TEST_POSTGRES_IMAGE="$(TEILO_TEST_POSTGRES_IMAGE)" $(GO) test -race -coverpkg=./internal/... -coverprofile=coverage/coverage.out ./...
	tools/check_server_coverage.sh server/coverage/coverage.out server

server-security:
	cd server && if command -v govulncheck >/dev/null 2>&1; then govulncheck ./...; else $(GO) run golang.org/x/vuln/cmd/govulncheck@v1.11.0 ./...; fi
	cd server && if command -v gosec >/dev/null 2>&1; then gosec -exclude-generated ./...; else $(GO) run github.com/securego/gosec/v2/cmd/gosec@v2.30.0 -exclude-generated ./...; fi

server-licences:
	GO=$(GO) GO_LICENSES_PACKAGE=github.com/google/go-licenses/v2@v2.0.1 tools/check_server_licences.sh server tools/licence-allowlist.txt

server-build:
	cd server && $(GO) build ./...

app-run:
	cd app && $(FLUTTER) run

app-get:
	cd app && $(FLUTTER) pub get

app-format:
	cd app && dart format --set-exit-if-changed .

app-analyze:
	cd app && $(FLUTTER) analyze --fatal-infos

app-generate:
	cd app && dart run build_runner build --delete-conflicting-outputs
	cd app && $(FLUTTER) gen-l10n

app-test:
	FLUTTER=$(FLUTTER) tools/run_flutter_tests.sh --coverage
	$(PYTHON) tools/check_app_coverage.py --app-root app --lcov app/coverage/lcov.info

app-test-clean:
	tools/clean_flutter_test_orphans.sh

app-goldens:
	cd app && $(FLUTTER) test test/design/components/components_golden_test.dart test/design/motion_test.dart

app-build-android:
	cd app && $(FLUTTER) build apk --debug
	cd app && $(FLUTTER) build apk --release

app-build-ios:
	cd app && $(FLUTTER) build ios --no-codesign

app-drift-check: app-generate
	git diff --exit-code -- app/lib app/drift_schemas app/test/core/database/generated_migrations

app-licence-check:
	$(PYTHON) tools/check_app_licences.py --check --app-root app

e2e:
	@echo "error: e2e is not available yet; end-to-end tests arrive in Phase 5" >&2; exit 1
