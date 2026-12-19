# Phase 3 — App Foundation Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Build the Flutter app foundation: scaffold/toolchain/l10n, Kern Glass design tokens + components + goldens + motion, local Drift database + migrations, money and ledger pure Dart domains, typed API client, auth gateway + boot/config, outbox/sync/push/pull/SSE engine with conflict policy, router shell and navigation chrome, test harnesses and app CI gates.

**Architecture:** `app/` is Flutter package `teilo` (Android + iOS): `lib/design/{tokens,components,motion}` (tokens only, components golden-tested), `lib/core/{config,database,api,auth,money,ledger,sync}` (pure Dart domains + Drift repos + sync engine; no business state in widgets), `lib/features/<name>/` (added in Phase 4), `lib/app/` (go_router shell + guards + deep links). Local-first: Drift/SQLite is the UI source of truth; writes go through `MutationWriter` → Drift transaction (entity + outbox row) → `SyncController.kick()`; the UI never waits on the network.

**Tech Stack:** Flutter 3.50.3 / Dart 3.14.3. `flutter_riverpod` 3.5.0, `riverpod_annotation` 4.0.8, `go_router` 18.2.1, `supabase_flutter` 2.18.5, `flutter_secure_storage` 11.2.0, `google_sign_in` 7.2.0, `sign_in_with_apple` 8.2.0, `drift` 2.36.0, `drift_flutter` 0.3.1, `dio` 5.11.1, `freezed_annotation` 3.1.0, `json_annotation` 4.12.0, `firebase_core` 5.3.0, `firebase_messaging` 17.2.0, `connectivity_plus` 7.3.2, `app_links` 7.2.2, `share_plus` 13.3.1, `package_info_plus` 10.2.2, `url_launcher` 6.3.3, `intl` 0.20.3, `flutter_localizations` SDK, `uuid` 4.7.0, `lucide_icons_flutter` 4.0.5, `animations` 3.0.0. Dev: `build_runner` 2.17.2, `drift_dev` 2.36.0, `riverpod_generator` 4.0.10, `riverpod_lint` 3.2.0, `custom_lint` 0.8.1, `freezed` 4.0.3, `json_serializable` 6.15.2, `very_good_analysis` 11.1.0, `mocktail` 1.0.5, `alchemist` 0.15.0, `patrol` 4.12.0, `flutter_native_splash` 2.4.8, `flutter_launcher_icons` 0.14.4, `test` 1.34.0.

**Spec:** [`docs/superpowers/specs/2026-12-19-teilo-design.md`](../specs/2026-12-19-teilo-design.md) §5, §6.2, §6.6, §7, §8; design source [`docs/design/ui-spec.md`](../../design/ui-spec.md), [`theme-tokens.md`](../../design/theme-tokens.md), [`mockup/`](../../design/mockup/index.html), [`screens/`](../../design/screens/).
**Peer review:** two independent hardened review passes (2026-12-19) — CHANGES REQUIRED both times; findings resolved in this revision (see [`REVIEW_LOG.md`](REVIEW_LOG.md)).

## Global Constraints

- All colours, lengths, radii, durations and curves exist once in `lib/design/tokens/` (or `lib/design/motion/` for motion helpers); a test (and lint) rejects colour/duration/curve literals outside those directories. Token values must match `theme-tokens.md` exactly.
- Dark-only; no light theme; fonts bundled OFL assets (Archivo, Inter Tight, JetBrains Mono) — no `google_fonts` at runtime; money figures use tabular numerals.
- Local-first: every screen reads Drift; writes commit locally in one transaction with an outbox row before any network call; no blocking spinners after boot; sync is background.
- No floating point in the money path (`int` minor units + currency exponent); format/parse via `intl` 0.20.3; reject excess decimals.
- All user-facing strings go through ARB (`lib/l10n/app_en.arb`, `gen-l10n`); only `en` ships; ICU plurals for counts.
- Auth: `AuthGateway` interface (SupabaseAuthGateway + FakeAuthGateway); session stored via `flutter_secure_storage` adapter; one account per device; sign-out/server change wipes local DB + outbox. `signUp` returns `SignUpResult{requiresEmailConfirmation}`; `resendVerificationEmail(email)` exists; server change constructs a fresh gateway/client (not a static singleton).
- Telemetry: none in the app; debug logging only behind `kDebugMode`, redacts headers/bodies; never log emails/tokens/descriptions/notes/amounts. Core/sync never embeds user-facing English copy: conflict/left/refresh outcomes are typed notice events (`NoticeKind` + params); the UI formats them through ARB.
- Code quality: `dart format --set-exit-if-changed`, `flutter analyze --fatal-infos` (`very_good_analysis` + riverpod/custom lint), generated files committed and drift-checked (`build_runner`, `flutter gen-l10n`), coverage gates: exact 100% targets `lib/core/money/`, `lib/core/ledger/`, `lib/core/sync/sync_policy.dart` (pure decision/merge/conflict functions extracted from engines); overall `lib/` ≥ 85% excluding generated (`*.g.dart`, `*.freezed.dart`, `lib/l10n/generated/**`); golden tests with bundled fonts + reduced-motion/text-scale/phase variants.
- Conventional commits: subject ≤ 50 chars, ≤ 5 body bullets; TDD; update docs (`docs/progress.md`, `docs/verify-register.md`) as decisions land.
- Every task with behaviour follows: write failing test(s) first → confirm failure → implement → regenerate code/goldens if needed → run tests → commit.

## Review Focus

- **Outbox coalescing while a request is in flight** — edit A starts a mutation; edit B arrives before the response. The newer payload must survive with `base_version` = server version, a fresh `op_id` and no lost/duplicated change; if the response is for the older `local_seq`, the outbox row stays. Test in Task 11.
- **Pull batch atomicity and cursor ordering** — a crash/constraint while applying a pull batch must roll back the whole Drift transaction and leave the cursor unchanged; unknown groups must trigger one snapshot merge; `cursor_expired` must wipe + bootstrap. Test in Task 12.
- **SSE connected must not poll; disconnected uses 30 s fallback only in foreground** — fake-clock test asserts zero fallback ticks while SSE is connected, one 30 s periodic trigger only while disconnected/foreground, and triggers coalesce single-flight. Test in Task 12.
- **Money parsing/formatting exponent edge cases** — JPY (0), KWD (3), CLF (4), grouping `1,234.56`, rejection of extra decimals, no float rounding; test in Task 7.
- **Conflict/left-group rejection path** — 409/validation/membership rejection drops the outbox row, restores the server state (pull/snapshot for 409/422, local restore for rejection), emits a typed notice naming the actor only when resolvable from local profiles; pending writes for a left group are rejected and the group becomes read-only. Test in Tasks 11/12/14.

---

### Task 1: Flutter scaffold, dependencies, fonts/assets, analysis and l10n

**Files:**
- Create: `app/pubspec.yaml`, `app/analysis_options.yaml`, `app/l10n.yaml`, `app/lib/l10n/app_en.arb`, `app/lib/main.dart`, `app/lib/app/app.dart`, `app/test/app_boot_test.dart`, `app/assets/fonts/` (3 variable font files + OFL licence texts), `app/assets/fixtures/currencies.json` (copied by `tools/sync_fixtures.py`), `app/assets/icon/brandmark.svg` (vector source: white/signal `T` mark on graphite rounded tile) + raster PNGs (`app/assets/icon/icon-1024.png`, `app/assets/icon/foreground.png`, `app/assets/splash/splash.png` rendered from the SVG; documented generation command/script `app/tool/render_brandmark.sh` using macOS/rsvg or checked-in renders) + `flutter_launcher_icons.yaml` + `flutter_native_splash.yaml`, Android/iOS platform folders from `flutter create --org app --project-name teilo --platforms android,ios app`, `app/.metadata`
- Modify: `Makefile` (replace placeholder `app-run`/`app-test`/`app-analyze` with real commands in this same commit, because Phase 0 `gate/app` switches on `app/pubspec.yaml`), `docs/progress.md`

**Interfaces:**
- Consumes: `.fvmrc` Flutter 3.50.3; `api/fixtures` sync tool; design tokens source (for later tasks).
- Produces: package `teilo`, app display name `Teilo`, bundle/application id **`app.teilo`** (`flutter create --org app --project-name teilo` produces Android applicationId `app.teilo` and iOS bundle id `app.teilo`; verify both; preserve Phase 0 `app/assets/fixtures` and `app/test/fixtures` copies before/after create), `AppLocalizations` generated delegate (`lib/l10n/generated/` committed and drift-checked), `TeiloApp` widget with `MaterialApp` dark theme placeholder (replaced in Task 13), font families `Archivo`, `Inter Tight`, `JetBrains Mono` registered in `pubspec.yaml` assets; `app/assets/fixtures/currencies.json` identical to canonical; `l10n.yaml` (`arb-dir: lib/l10n`, `template-arb-file: app_en.arb`, `output-localization-file: app_localizations.dart`, `output-dir: lib/l10n/generated`, `synthetic-package: false` if needed for SDK version; verify `flutter gen-l10n` output committed). Brandmark `T` on graphite/signal generates Android/iOS launcher icons with `flutter_launcher_icons` 0.14.4 and splash with `flutter_native_splash` 2.4.8 (no raster logo assets; generated files committed).

- [ ] **Step 1: Write the failing boot test**

`app/test/app_boot_test.dart`: pump `TeiloApp` with overridden localization delegates; expect `Teilo` app title/boot surface and no overflow; assert `AppLocalizations.of(context)` returns English strings; fixture asset loads with `rootBundle.loadString('assets/fixtures/currencies.json')` and has EUR/JPY.
- [ ] **Step 2: Run to fail** — `cd app && flutter test test/app_boot_test.dart` → FAIL (no app).
- [ ] **Step 3: Create scaffold + dependencies**

Run `flutter create --org app --project-name teilo --platforms android,ios app` (preserve `docs/` outside and existing `app/assets/fixtures`/`app/test/fixtures` copies; verify Android `applicationId "app.teilo"` and iOS `PRODUCT_BUNDLE_IDENTIFIER = app.teilo`), replace pubspec with pinned versions above + assets (`assets/fonts/`, `assets/fixtures/currencies.json`), `flutter pub get`; add OFL font files from official Google Fonts/Archivo/Inter Tight/JetBrains Mono repositories with licence texts `assets/fonts/OFL-Archivo.txt`, `OFL-InterTight.txt`, `OFL-JetBrainsMono.txt`; run `python3 tools/sync_fixtures.py --only currencies`; add `analysis_options.yaml` (include very_good_analysis, enable custom_lint + riverpod_lint) and minimal ARB (`appTitle: "Teilo"` etc), run `flutter gen-l10n` and commit generated l10n; generate launcher icons/splash with pinned `flutter_launcher_icons`/`flutter_native_splash` configs; create `TeiloApp` with dark `ThemeData` scaffold until Task 13.
- [ ] **Step 4: Verify**

Run: `cd app && dart format --set-exit-if-changed . && flutter analyze --fatal-infos && flutter test test/app_boot_test.dart` → PASS. Also verify `cmp ../api/fixtures/currencies.json assets/fixtures/currencies.json`.
- [ ] **Step 5: Commit**

```bash
git add app Makefile docs/progress.md
git commit -m "feat(app): scaffold Flutter app"
```

---

### Task 2: Test harnesses, fakes and fixtures (clock/timers, golden phases, fixtures loader)

**Files:**
- Create: `app/test/support/fake_clock.dart`, `fake_timers.dart`, `fixtures.dart`, `golden.dart`, `pump.dart`, `app/test/support/support_test.dart`; `app/integration_test/README.md` + minimal `integration_test/app_smoke_test.dart` placeholder (Patrol binding); modify `pubspec.yaml` dev/integration dependencies if needed.

**Interfaces:**
- Consumes: fonts/assets from Task 1.
- Note: interface fakes live with their interface tasks, not here — `fake_auth_gateway.dart` in Task 10, `fake_api.dart`/`fake_sse_connection.dart` in Task 9, `fake_connectivity.dart` in Task 12; all under `app/test/support/`; Task 14 extends them with scripted responses only.
- Produces:
  - `TeiloClock` interface `DateTime now()` + `FakeClock` with `advance(Duration)`; `ClockTimer`/`FakeClockTimers` scheduled timer abstraction so `FakeClock.advance` fires due timers deterministically (used by SyncController fallback/backoff tests in Tasks 11–12, not invented later).
  - `fixtures.dart`: loads `test/fixtures/ledger/split-vectors.json` and `assets/fixtures/currencies.json`; typed raw maps for tests.
  - `golden.dart`: `goldenTest(name, builder, {size, platforms, textScale, reducedMotion, phases = const [0, .5, 1]})` configured with `alchemist` + bundled fonts (`FontLoader` for Archivo/Inter Tight/JetBrains Mono), `Ahem` disabled, `disableAnimations` via `MediaQuery`, deterministic `FakeAsync`/surface sizes 390×844 logical @2x; helper captures animated frames at `t=0/.5/1` by pumping a fake clock/controller phase (`goldenPhases` wrapper takes an `Animation<double>`/controller factory), and selects platform (`TargetPlatform.iOS`/`android`).
  - `pump.dart`: `pumpTeilo(tester, Widget child, {overrides, platform, textScale, reducedMotion})` wrapping `ProviderScope`, `MaterialApp` with localization/theme tokens and `MediaQuery`.
  - Golden/clock/pump/fixtures only here; interface fakes are created with their owning interfaces (Task 9 `FakeApi`/`FakeSseConnection`, Task 10 `FakeAuthGateway`, Task 12 `FakeConnectivity`).
- Tests: support test verifies fixture loaders, `FakeClock.advance` changes `now()`, golden helper runs a sample widget and produces a golden file? (use a trivial test ensuring helper config sets surface size/fonts; actual component goldens in Tasks 4–5).

- [ ] **Step 1: Write support tests**, Step 2 implement, Step 3 `cd app && flutter test test/support/support_test.dart` PASS, Step 4 commit `test(app): add test harnesses`.

---

### Task 3: Design tokens and token-literal lint

**Files:**
- Create: `app/lib/design/tokens/teilo_colors.dart`, `typography.dart`, `spacing.dart`, `radii.dart`, `sizes.dart`, `motion.dart`, `glass.dart`, `icons.dart`, `tokens.dart` (barrel); `app/test/design/tokens_test.dart`, `token_literal_lint_test.dart`.

**Interfaces:**
- Consumes: `docs/design/theme-tokens.md` exactly.
- Produces:
  - `TeiloColors extends ThemeExtension<TeiloColors>` with fields for every core/translucent/semantic colour token (`graphite #0B0C0F`, `panel #121419`, `panel2 #191C23`, `sheet #101217`, `hsheet #121419`, `paper #F1EEE6`, `ink #0B0C0F`, `muted #AEAB9E`, `faint #8F8D82`, line rgba(241,238,230,.12) / .24, signal #FF6A2B, acid #D8F558, rose #FF6B84, dim #3A3E48, roseDark #C2324C, money positive/negative/neutral, scrim, grid/glow, tints/borders as listed) + static const raw constants (`TeiloColors.graphite` etc) and `copyWith/lerp`.
  - `TeiloTypography`: `TextTheme` with bundled family names, display styles (`authLogo 66/0.9 w900 stretch 110`, `heroAmount 62-66`, `amountBig 58`, `amount 48`, `title 42`, `groupTitle 34`, `greet 31`, `sectionHero 28`, `bigNumber 24-26`, `rowAmount 15-16`, `titleSheet 19`, `titleExpense 22`), body (`13-14.5`), mono labels (`9-10` uppercase tracking), CTA label (`11.5` mono 800); `tabularFigures` helper (FontFeature.tabularFigures); `fontFamily` constants.
  - `TeiloSpacing` constants (2,4,6,8,10,12,14,16,18,20,22,24,28,32,40,46,54,62; screen horizontal 18, auth 22, radius? separate), `TeiloRadii` (xs6, sm8, md12, key14, lg16, xl22, 2xl26, sheet32/38, pill999, navAndroid28), `TeiloSizes` (device 390×844 ref, key 44, tall key 54, cta 58, icon key 44, fab 62/64, nav queries etc).
  - `TeiloMotion`: durations (`press 140ms`, `quick 160ms`, `standard 240ms`, `emphasized 300ms`, `exit 220ms`, `stagger 30ms`, `laneStagger 70ms`, `laneDot 1900ms`, `bar 800ms`, `pop 550ms`, `count 640ms`, `flash 1700ms`, `pulse 750ms`, `sweep 1000ms`, `boot 1500ms/750ms`, `sheet 600ms/340ms`, `hsheet 600ms/320ms`, `banner 650ms/360ms`, `check 500ms`, `routeIos 500ms`, `routeAndroid 340ms`), curves (`easeStandard cubic-bezier(.22,.9,.24,1)` via `Cubic(0.22,0.9,0.24,1)`, `spring Cubic(0.34,1.42,0.5,1)`, `emphasized Cubic(0.2,0,0,1)`), `SpringDescription` constants, `TeiloMotion.resolve(BuildContext)` returns zero durations + `Curves.linear` page cut when `MediaQuery.disableAnimationsOf(context)`.
  - `GlassStyle` enum (`liquid`, `tinted`, `solid`, `contrast`) + `TeiloGlass` builders for `liquid` gradient/blur 24/specular/rim, tinted `rgba(30,32,38,.9)`, solid `#1E2128`, contrast `#16181D` outline; `signalTint` gradient.
  - `TeiloIcons` curated group glyph map `{plane, home, food, gift, mountain, briefcase, heart, sparkles}` → Lucide `IconData` (or custom `IconData` resolved from `lucide_icons_flutter` constants; test each is non-null), category code/tone map for 12 categories, avatar tones list.
  - `token_literal_lint_test.dart`: scans `lib/` Dart files excluding `lib/design/tokens/` and `lib/design/motion/` (and generated `*.g.dart`/`*.freezed.dart`) for `Color(0x`, `Color.fromARGB`, `Colors.`, `Duration(`, `Cubic(`, `Curves.` outside token files; fails on hits (allow `const Duration.zero`? no, use tokens).

- Tests: exact token values compare against a reference table in test (hex/ms/radii); `ThemeExtension.lerp/copyWith`; token literal lint passes on empty sample and fails on temp fixture source containing `Color(0xFF000000)`, `Color.fromRGBO(1,2,3,1)`, `Duration(milliseconds: 5)`, `Radius.circular(7)`, `BorderRadius.circular(7)`; note lint scans `lib/` only so test temp files passed via helper `scanSourceForLiterals(source)` exposed from test helper; WCAG contrast test computes ratios for all §2 text/surface pairs (paper/muted/faint on panel/graphite; ink on signal/acid/rose/paper; acid/rose/signal on panel) and asserts ≥ 4.5:1 normal / ≥ 3:1 large, failing on regressions.
- Steps: write failing tests → implement tokens → `cd app && flutter test test/design` PASS → commit `feat(app): add Kern Glass tokens`.

---

### Task 4: Motion layer, page transitions and animation helpers

**Files:**
- Create: `app/lib/design/motion/teilo_page_route.dart`, `stagger.dart`, `tween_number.dart`, `flash.dart`, `draw_check.dart`, `pressable.dart`; tests `app/test/design/motion_test.dart`.

**Interfaces:**
- Consumes: `TeiloMotion`, `TeiloColors`, tokens.
- Produces:
  - `Page<T> teiloPage<T>({required Widget child, required String path, required TeiloTransitionKind kind})` for use in `GoRoute.pageBuilder` with `pageKey: ValueKey(path)`; `kind` is `push|root` for route definitions; the transition derives push vs pop from `primaryAnimation`/`secondaryAnimation` (pop is the reverse of the same push spec when popping), never from a manually passed `forward|pop` flag. iOS: push 500 ms ease from `translateX(72px)`+fade, pop reverse (`-56px`+fade as secondary); tab/root 500 ms ease scale `.985` + `ImageFiltered` blur 8 logical px applied only during the transition (token duration, frame test, disabled under reduced motion); Android: 340 ms emphasized, push 30px / pop -30px, root scale .94. Uses `FadeTransition`/`SlideTransition`/`ScaleTransition`; reduced motion returns `NoTransitionPage`. Tests assert primary/secondary/route durations + platform offsets + pageKey.
  - `StaggeredEntrance(index, child, {maxDelayIndex=8})`: rise 18px translate + fade, per-index 30ms delay capped at 8, plays once per mount (`initState` only), reduced motion returns child.
  - `TweenedNumber(value, formatter, {duration})`: animates old→new integer via `IntTween`, static first paint, reduced motion immediate, retargets from current value on updates.
  - `FlashOnChange(key/highlight)`: acid flash 1700ms + inset accent bar.
  - `DrawCheck` with `CustomPainter` + `PathMetrics` 500ms + 80ms delay; reduced motion static complete.
  - `Pressable` scale 0.98–0.96 on press with token curve/duration, respects reduced motion.
- Tests: widget tests assert route transition uses token duration/offset/platform/pageKey and pop via secondary animation; reduced motion zero; Stagger plays once (rebuild doesn't reset), max 8 delays; tween first paint static and animates to new value; DrawCheck reduced motion static; golden frames at t=0/.5/1 for route/stagger/tween/check/flash. Commit `feat(app): add motion layer`.

---

### Task 5: Design components and golden tests (primitives + composites + nav)

**Files:**
- Create: `app/lib/design/components/teilo_tile.dart` (shared Tile/Card surface incl paper variant), `teilo_key.dart`, `teilo_cta.dart`, `teilo_field.dart`, `teilo_search.dart`, `teilo_segmented.dart`, `teilo_toggle.dart`, `teilo_checkbox.dart`, `teilo_stepper.dart`, `teilo_avatar.dart`, `teilo_group_tile.dart`, `teilo_category_tile.dart`, `teilo_chip.dart`, `teilo_pill.dart` (`TeiloSyncPill`), `teilo_strip.dart`, `teilo_notice.dart` (`TeiloNoticeToast`), `teilo_empty_card.dart`, `teilo_sheet.dart`, `teilo_hsheet.dart`, `teilo_amount_keypad.dart`, `teilo_split_bar.dart`, `teilo_stat_bar.dart`, `teilo_banner.dart`, `teilo_skeleton.dart`, `ios_liquid_glass_nav.dart`, `android_kern_bar.dart`, `components.dart` barrel; tests `app/test/design/components/*_test.dart` + goldens under `app/test/design/components/goldens/`.

**Interfaces:**
- Consumes: tokens + motion + `lucide_icons_flutter`; `AppLocalizations` for labels passed by callers.
- Produces component APIs matching `ui-spec.md` §4 (names/content/visuals from spec):
  - Keys: `TeiloKey(label, {onTap, icon, variant: default|signal|danger, size: default|small|tall, fullWidth, enabled, semanticLabel})`, `TeiloCta(label, {onTap, state: idle|busy|saved|disabled|danger, onBusyLabel})` with 58px/19 radius/signal glow/check; `TeiloTextButton(label, {variant: standard|quiet|inline|danger|linkrow, onTap})`.
  - Inputs: `TeiloField(label, controller, {placeholder, readOnly, obscureText, keyboardType, autofillHints, errorText, helperText})`; `TeiloSearch(controller, {placeholder, onChanged})`; `TeiloSegmented<T>(options, selected, onChanged, {columns})` with spring thumb; `TeiloToggle(value, onChanged, {semanticLabel})`; `TeiloCheckbox(value, onChanged)`; `TeiloStepper(display, onDec, onInc, {canDec, canInc})`; `TeiloAmountKeypad(controller, {wholeUnits, onDone})` using token keypad layout (digits append minor units, cap 10, strip leading zero, caret).
  - Display: `TeiloAvatar(initials, tone, {size})`, `TeiloGroupTile({code, tone, icon, size})`, `TeiloCategoryTile(code, tone)`, `TeiloBalanceChip(text, tone)`, `TeiloSyncPill(status, label)`, `TeiloOfflineStrip(text, {error})`, `TeiloNoticeToast(text, onDismiss)`, `TeiloEmptyCard(kicker, body, {action})`, `TeiloSplitBar(segments)`, `TeiloStatBar(value, {leading})`, `TeiloBanner(...)`, `TeiloSkeleton...`.
  - Sheets/nav: `TeiloSheet` (full sheet iOS top 54/radius 32, Android full height/top padding 34; header Cancel/title/meta; body scroll; grabber; scrim; slide tokens), `TeiloHSheet` (compact bottom sheet iOS inset 8 radius 38 / Android full width radius 30, slide tokens), `IosLiquidGlassNav` (4 tabs icon+label, lens, condensed state, glass styles liquid/tinted/solid/contrast, bottom safe area) and `AndroidKernBar` (4 tabs, selected pill, hide/show on scroll with tokens). Both take `currentIndex`, `onTap`, `condensed`/`hidden`, `glassStyle`.
- Golden tests: each component golden at normal + reduced motion (where animated) + text scale 200% for text-bearing components, plus **phase frames t=0/.5/1** for animated components using Task 2's `goldenTest(phases: ...)`; iOS/Android variants for sheets/nav/glass styles (liquid/tinted/solid/contrast); run `flutter test --update-goldens` once to commit goldens, then verify normally. Widget tests assert semantics labels, tap callbacks, disabled states, keypad digit/cap behavior, segmented selection, toggle switch, nav condensed/hidden transitions, glass style changes, hit targets ≥48 dp, focus ring on keyboard focus.

- Steps: write failing widget/golden tests → implement components → update goldens → `cd app && flutter test test/design/components` PASS → commit `feat(app): add design components`.

---

### Task 6: Drift local database, schema snapshot and DAOs

**Files:**
- Create: `app/lib/core/database/app_database.dart`, `tables/*.dart`, `daos/*.dart`, `schema.dart`, `providers.dart`; `app/drift_schemas/app_database/v1/schema.json`; tests `app/test/core/database/*_test.dart`.

**Interfaces:**
- Consumes: `drift` 2.36.0 / `drift_flutter` 0.3.1; `uuid`; `json_annotation`.
- Produces tables (columns snake_case via Drift; local tables):
  - `profiles`: id text PK, email text, displayName text, avatarColor int, locale text, notificationPrefs text json, serverVersion int, updatedAt DateTime, deleted bool.
  - `groups`: id text PK, name text, currency text, icon text, color int, simplifyDebts bool, createdBy text, serverVersion int, updatedAt DateTime, deleted bool.
  - `group_members`: groupId text, userId text, role text, muted bool, joinedAt DateTime, leftAt DateTime?, serverVersion int, updatedAt DateTime, PK(groupId,userId).
  - `expenses`: id text PK, groupId text, description text, amountMinor int, currency text, category text, expenseDate text (`YYYY-MM-DD` string), notes text?, splitMode text, createdBy text, serverVersion int, updatedAt DateTime, deleted bool.
  - `expense_payers`: expenseId text, userId text, amountMinor int, PK(expenseId,userId).
  - `expense_splits`: expenseId text, userId text, amountMinor int, inputValue int?, PK(expenseId,userId).
  - `settlements`: id text PK, groupId text, fromUserId text, toUserId text, amountMinor int, currency text, settlementDate text, note text?, createdBy text, serverVersion int, updatedAt DateTime, deleted bool.
  - `comments`: id text PK, groupId text, expenseId text, authorId text, body text, serverVersion int, createdAt DateTime, updatedAt DateTime, deleted bool.
  - `activities`: id text PK, groupId text, type text, actorId text, expenseId text?, settlementId text?, commentId text?, payload text json, createdAt DateTime.
  - `outbox`: `scopeKey` text PK (normative command-specific scheme: `profile:<uid>`, `group:<gid>`, `expense:<gid>:<id>`, `settlement:<gid>:<id>`, `comment:<gid>:<id>`, `group_member_add:<gid>:<uid>`, `group_member_mute:<gid>:<uid>`, `group_member_remove:<gid>:<uid>` — includes `groupId`/command so group_member commands never collide across groups or commands), entityType text, entityId text, groupId text?, op text (`create|update|delete`), payload text json?, baseVersion int?, opId text (fresh pending idempotency key), localSeq int (**global monotonic sequence from `local_meta.outbox_local_seq`, one value for all rows, never reused**), attempts int, nextAttemptAt DateTime?, lastError text?, inFlight bool default false, inFlightLocalSeq int?, inFlightOpId text?, **inFlightPayload text json?, inFlightOp text?, inFlightBaseVersion int?** (full snapshot of the request in flight); index on localSeq.
  - `local_meta`: key text PK, value text (keys `cursor`, `server_url`, `installation_id`, `user_id`, `last_sync_at`, `push_prompt_requested`).
  - `cached_config`: id int PK default 1, json text, fetchedAt DateTime.
  - DAOs/queries: watch active groups with my net? (ledger computed in Dart from rows; DAOs expose watchers for groups/members/expenses/settlements/comments/activities filtered `deleted == false` and group active), `OutboxDao` (upsert coalescing row, bump localSeq, delete, next due order by localSeq), `LocalMetaDao`, `ConfigDao`; `writeSyncEntities(SyncChange/Bootstrap/Snapshot)` transaction method (implemented Task 12; DAO methods ready).
  - `drift_schemas` snapshot via `dart run drift_dev schema dump lib/core/database/app_database.dart drift_schemas/app_database`; migration test helper `test/core/database/migration_test.dart` with `drift_dev schema generate`/`SchemaVerifier` (set up now for v1; future migrations tested).
- Tests: create in-memory DB (`AppDatabase.forTesting(NativeDatabase.memory())`), CRUD/coalescing constraints, watchers emit on changes, foreign keys enabled, outbox scope-key coalescing updates payload/localSeq and keeps in-flight sent snapshot separate, snapshots verify schema version; migration snapshot generated with verified command `dart run drift_dev schema dump lib/core/database/app_database.dart drift_schemas/app_database` and matches current schema (`drift_dev schema steps`).
- Steps: write failing DB tests → implement → run `dart run build_runner build --delete-conflicting-outputs` → dump schema → `flutter test test/core/database` PASS → commit `feat(app): add Drift local database`.

---

### Task 7: Money domain (Currency, Money, formatter, parser)

**Files:**
- Create: `app/lib/core/money/currency.dart`, `money.dart`, `money_formatter.dart`, `money_parser.dart`; tests `app/test/core/money/*_test.dart`.

**Interfaces:**
- Consumes: `assets/fixtures/currencies.json`; `intl` 0.20.3; `NumberFormat`/locale.
- Produces:
  - `class Currency { final String code, name, symbol; final int exponent; }`; `CurrencyCatalog.load(String json)` / `CurrencyCatalog.fromAsset()` (loaded at boot, immutable); `Currency? lookup(String code)`.
  - `class Money implements Comparable<Money> { final int minorUnits; final Currency currency; ... }` (no double fields/methods; `+`, `-`, unary minus, `isZero`, `isPositive`, `isNegative`, `compareTo`; mismatched currencies always throw `CurrencyMismatchError` — no `assert`).
  - `MoneyFormatter.format(Money, {String? locale})`: inserts decimal separator into integer string per exponent (0 no decimals; 2/3/4), locale grouping (`intl`), currency symbol/placement, U+2212 for negatives; no float; `formatSigned(Money)` uses `+`/`−`.
  - `MoneyParser.parse(String input, Currency, {String? locale}) -> Money` throwing `MoneyParseException` with reason enum `empty|invalid|tooManyDecimals|negative|overflow`: accepts locale decimal separator and grouping; rejects more decimals than exponent; max 999,999,999,999 minor units; no floats (operate on digit strings).
- Tests: table across USD/EUR/GBP/INR exponent 2, JPY 0, KWD 3, CLF 4, locale grouping `1,234.56`, negative uses `−`, signed; parser accepts `1234.5`/`1,234.56`/`12.345` for KWD, rejects `1.234` for EUR, `500.1` for JPY, zero/empty/negative, overflow; property loop seeded random integers round-trip format→parse; CurrencyMismatchError thrown for arithmetic across currencies; 100% coverage; source test rejects `double`, `toDouble`, `double.parse`, `num.parse` (not plain `int.parse`) in `lib/core/money`.
- Steps: write failing tests → implement → run tests + coverage 100% → commit `feat(app): add money domain`.

---

### Task 8: Ledger pure Dart (split allocator, balances, debt simplifier, group ledger)

**Files:**
- Create: `app/lib/core/ledger/split_allocator.dart`, `balance_calculator.dart`, `debt_simplifier.dart`, `group_ledger.dart`; tests `app/test/core/ledger/*_test.dart`.

**Interfaces:**
- Consumes: shared split vectors fixture copy (`test/fixtures/ledger/split-vectors.json`), `uuid`.
- Produces:
  - `SplitAllocator.allocate(int total, List<Weight> weights) -> Map<String,int>` largest remainder with tie ascending user id (input order arbitrary; sort ids lexicographically); `Weight{userId, weight}` validation; `canonicalSplit(SplitMode, total, List<SplitInput>)` matching server `CanonicalSplit` (equal/percent/shares/exact; errors `AllocationMismatch`/`InvalidSplit`).
  - `BalanceCalculator.pairwiseEdges({required List<String> members, required List<ExpenseLedgerRow> expenses, required List<SettlementRow> settlements}) -> Map<PairKey,int>` exact nested loop over ascending user ids for payers/splits; settlements subtract; `netByMember`; `pairwiseZeroFor(member)`. `PairKey` is an unordered pair sorted lexicographically `a < b`; positive value means **a owes b** (settlement `from→to` subtracts from `(min,max)` direction, reversing when `from > to`). Types `ExpenseLedgerRow{payers: Map<String,int>, splits: Map<String,int>}`, `SettlementRow{from,to,amountMinor}`; `SplitInput{userId, amountMinor, inputValue?}`.
  - `DebtSimplifier.simplify(Map<String,int> net) -> List<Transfer>` greedy largest debtor/largest creditor, ties smallest user id, at most n−1, deterministic; `directTransfers(pairwiseEdges)` netting opposite edges.
  - `GroupLedger` view model: `plan(bool simplify)` returns simplified/direct list; `net`, `standWhere`, `balances`; helper for row effect (`yourEffect(expense)` = paid − share), participant shares.
- Tests: load split-vectors JSON and assert every expected map; property tests with seeded `Random` (1000 iterations) for split conservation (sum == total), determinism (shuffle inputs same result), balances conservation (`sum net == 0`), edges row/col sums, settlement reversal, simplify <= n−1 and preserves net, determinism under member order permutation; multi-payer tie cases; 100% coverage.
- Steps: write failing tests → implement → run tests + coverage 100% → commit `feat(app): add ledger domain`.

---

### Task 9: API DTOs, Dio client, failures and logging

**Files:**
- Create: `app/lib/core/api/models/*.dart` (freezed/json_serializable DTOs mirroring OpenAPI: `Profile`, `PublicProfile`, `NotificationPrefs`, `Group`, `GroupWithMemberships`, `GroupMember`, `Expense`, `ExpensePayer`, `ExpenseSplit`, `Settlement`, `Comment`, `Activity`, `Device`, `DeletedEntity`, `InvitePreview`, `InviteListResponse`, `InviteCreateResponse`, `InviteAcceptResponse`, `SyncPullResponse`, `SyncChange`, `BootstrapResponse`, `SnapshotResponse`, `ActivityListResponse`, request bodies per mutation — names match OpenAPI components exactly); `app/lib/core/api/api_client.dart`, `dio_client.dart`, `failures.dart`, `problem.dart`, `token_provider.dart`, `idempotency_key.dart`, `sse_connection.dart` (`SseConnection` + `CursorEvent{seq}` interface owned here), `interceptors/*.dart`, `app/test/support/fake_api.dart` + `fake_sse_connection.dart`; tests `app/test/core/api/*_test.dart`.

**Interfaces:**
- Consumes: `dio` 5.11.1, `freezed_annotation`, `json_annotation`, `uuid` (UUIDv7), OpenAPI contract (Phase 2).
- Produces:
  - `sealed class ApiFailure` subclasses: `NetworkFailure`, `TimeoutFailure`, `ConflictFailure({Problem problem, int? currentVersion, bool? currentDeleted, String? actorId})`, `ValidationFailure({Problem problem})`, `AuthFailure`, `NotFoundFailure({String code})`, `MemberFailure` (404 `not_member`), `CursorExpiredFailure` (410 `cursor_expired`), `RateLimitedFailure({Duration? retryAfter})` (429), `ForbiddenFailure` (403), `AlreadyExistsFailure`, `ServerFailure`, `UnknownFailure`; each has `messageKey`/safe message; `Problem` parsed from RFC 9457 (`type,title,status,detail,code,errors,actor_id,current_version,current_deleted` — no resource fields).
  - `abstract interface class SseConnection { Stream<CursorEvent> get cursorEvents; Stream<bool> get connected; Future<void> start(); Future<void> dispose(); }` with `CursorEvent{seq}`; implemented by `DioSseConnection` (reconnect backoff 1s→2s→5s→15s→30s cap, heartbeat comments ignored) and `FakeSseConnection` (Task 2). Task 12 consumes only this interface.
  - `TokenProvider` interface `Future<String?> accessToken()`, `Future<bool> refreshSession()`; `ApiClient` with typed methods for every endpoint in design spec §6.3 + `listInvites(groupId)`:
    - `Future<Profile> getMe()`, `updateMe(UpdateMeRequest)`, `deleteMe()`, `putDevice(id, RegisterDeviceRequest)`, `deleteDevice(id)`; `createGroup`, `updateGroup(id, req)`, `deleteGroup(id, baseVersion)`; `addGroupMember(groupId,userId)`, `removeGroupMember(groupId,userId)`, `setMyMuted(groupId, muted)`; `createInvite(groupId, {expiresInDays, maxUses})`, `listInvites(groupId)`, `revokeInvite(groupId, inviteId)`, `previewInvite(token)`, `acceptInvite(token)`; `createExpense`, `updateExpense`, `deleteExpense(id, baseVersion)`; `createSettlement`, `updateSettlement`, `deleteSettlement`; `createComment(expenseId, req)`, `updateComment`, `deleteComment`; `pullSync(cursor, limit)`, `bootstrap()`, `groupSnapshot(groupId)`, `activity(...)`; `SseConnection watchSync()`.
    - Every mutation accepts optional `IdempotencyKey` or generates `Uuid().v7()` and sends `Idempotency-Key`; outbox retries pass the row's snapshot key (`MutationContext{idempotencyKey}`).
    - `DioClient` config: base URL from config, timeouts, interceptors (auth bearer via TokenProvider; on 401 refresh once then sign-out callback; idempotency header; debug-only redacting logger logging method/route template/status only — never headers/body/query; no automatic mutation retries outside outbox).
- Tests: JSON round-trip DTOs with snake_case fields; fake `HttpClientAdapter`; problem mapping for every code (409 `actor_id/current_version/current_deleted` no PII, 404 not_member, 410 cursor_expired, 403, 429 Retry-After, 401, 422, 500); idempotency key header on every mutation and identical when supplied; debug logger redaction (no token/email/body/query); 401 refresh once then logout callback; timeout/network mapped; `DioSseConnection` parses `event: cursor\ndata: {"seq": 12}`, ignores heartbeats, reconnect backoff with fake timers; generated files committed (`build_runner`).
- Steps: write failing tests → implement DTOs + run build_runner → implement client/interceptors → `flutter test test/core/api` PASS → commit `feat(app): add typed API client`.

---

### Task 10: Auth gateway, secure session store, config repository and boot controller

**Files:**
- Create: `app/lib/core/auth/auth_gateway.dart`, `supabase_auth_gateway.dart`, `secure_session_store.dart`, `auth_controller.dart`; `app/test/support/fake_auth_gateway.dart` (single fake path); `app/lib/core/config/config_repository.dart`, `cached_config.dart`, `boot_controller.dart`; tests `app/test/core/auth/*_test.dart`, `config/*_test.dart`.

**Interfaces:**
- Consumes: `supabase_flutter`, `flutter_secure_storage`, `google_sign_in`, `sign_in_with_apple`, `ApiClient`, Drift `cached_config`/`local_meta`.
- Produces:
  - `class AuthSession { final String userId; final String accessToken; final String? refreshToken; final String? email; }`; `class AuthUser { userId, email, displayName }`; `class SignUpResult { final bool requiresEmailConfirmation; }`;
  - `abstract interface class AuthGateway { Stream<AuthSession?> authStateChanges(); Future<AuthSession?> restoreSession(); Future<AuthSession?> refreshSession(); Future<void> signInWithPassword(email,password); Future<SignUpResult> signUp(email,password,displayName); Future<void> resendVerificationEmail(email); Future<void> signInWithGoogle(); Future<void> signInWithApple(); Future<void> sendPasswordReset(email); Future<void> updatePassword(newPassword); Future<void> signOut(); }`;
  - `AuthGatewayFactory` interface `Future<AuthGateway> create(ServerConfig config)` + `SupabaseAuthGateway` built on a directly-constructed `SupabaseClient(config.authUrl, config.auth.publishableKey, authOptions: ..., localStorage: SecureSessionStore adapter)` (not the global `Supabase.initialize` singleton), so server change disposes the old gateway/client, clears secure storage, and constructs a fresh gateway for the new URL in-process; `GoogleSignIn`/`SignInWithApple` ID-token flows behind injectable `SocialSignIn` adapters; `FakeAuthGateway` in test support with scripted `SignUpResult`/results/stream.
  - `ConfigRepository`: `Future<ServerConfig> fetchConfig(Uri serverUrl)` GET `/v1/config` via plain Dio without auth, caches JSON in `cached_config`, returns cached on network failure (stale flag), validates `api_version == "v1"`, auth provider supabase, limits; `ServerConfig{apiVersion, authUrl, publishableKey, limits}`.
  - `BootController` + `AuthController` (Riverpod `AsyncNotifier<AuthState>`/StateNotifier; consumed by router guards): `AuthState { signedOut, bootstrapping, signedIn(userId) }`; `AuthController.resolveSession()`, `signOut({bool discardPending})`, `onAuthStateChanged`; boot order: read saved server URL (local_meta or default `https://api.teilo.app`, overridable compile-time `API_BASE_URL`) → fetch/cached config → factory creates Supabase gateway/client → restore session → if signed in `SyncController.ensureBootstrapped()` (Task 12) before first app frame, else Welcome; exposes `BootState` (`loading`, `readyAuthenticated(user)`, `readySignedOut`, `serverUnreachable(error)`); `completeSignOut({discardPending})` wipes user data DB tables + outbox + clears session + unregisters device best effort **while preserving `local_meta.server_url` and `installation_id`** (self-hosted server stays selected); `cached_config` is keyed by normalized server URL (or cleared when URL changes) so switching servers never reuses stale auth config; server change signs out + wipes + disposes gateway + creates new gateway for new URL. Tests cover preserved server URL after sign-out, cached config separation, gateway refreshSession/401 refresh.
  - `TokenProvider` implementation from AuthGateway session with refresh attempt once (gateway refreshSession).
- Tests: FakeAuthGateway sign-in/sign-up (confirmation required vs immediate)/resend/reset/sign-out/stream; gateway factory constructs fresh gateway for new URL and disposes old; secure storage persistence adapter; boot order with fake config API/cached config: saved server URL used, fetch failure falls back to cache, no cache offline shows unreachable error, restore session enters app, no session goes Welcome, signed-in boot awaits `ensureBootstrapped` before ready; server change wipes DB/outbox/session and recreates gateway in-process; Google/Apple calls via mocktail on injected SocialSignIn adapters.
- Steps: write failing tests → implement → `flutter test test/core/auth test/core/config` PASS → commit `feat(app): add auth and boot flow`.

---

### Task 11: Outbox, mutation writer, push engine and conflict policy

**Files:**
- Create: `app/lib/core/sync/outbox.dart`, `mutation_writer.dart`, `push_engine.dart`, `conflict.dart`, `notice_controller.dart`, `sync_policy.dart` (pure outbox coalescing/push-decision/conflict-routing functions — 100% coverage target), `app/lib/core/sync/group_snapshot_refresher.dart`; tests `app/test/core/sync/outbox_test.dart`, `push_engine_test.dart`, `conflict_test.dart`, `sync_policy_test.dart`.

**Interfaces:**
- Consumes: Drift DB/OutboxDao (Task 6), `ApiClient`/DTOs/`ApiFailure` (Task 9), `FakeClockTimers` (Task 2), `TransactionRunner`/`GroupSnapshotRefresher` hooks (Task 12 supplies snapshot application).
- Produces:
  - Mutation payloads are the Task 9 API request DTOs. `MutationWriter` methods (each runs one Drift transaction: local entity rows + outbox mutation, then calls injected `kickSync`):
    - `Future<void> upsertProfile(UpdateMeRequest req)`
    - `Future<void> createGroup(CreateGroupRequest req)`
    - `Future<void> updateGroup(String groupId, UpdateGroupRequest req)`
    - `Future<void> deleteGroup(String groupId, int baseVersion)`
    - `Future<void> addMember(String groupId, String userId)`
    - `Future<void> setMuted(String groupId, bool muted)`
    - `Future<void> leaveGroup(String groupId)`
    - `Future<void> removeMember(String groupId, String userId)`
    - `Future<void> createExpense(CreateExpenseRequest req)` / `updateExpense(String id, UpdateExpenseRequest req)` / `deleteExpense(String id, int baseVersion)`
    - `Future<void> createSettlement(CreateSettlementRequest req)` / `createSettlements(List<CreateSettlementRequest> reqs)` (all rows + outbox rows in **one** transaction; rollback all if any fails) / `updateSettlement(String id, UpdateSettlementRequest req)` / `deleteSettlement(String id, int baseVersion)`
    - `Future<void> createComment(String expenseId, CreateCommentRequest req)` / `updateComment(String id, UpdateCommentRequest req)` / `deleteComment(String id, int baseVersion)`
    - `NoticeController` (Riverpod `Notifier<NoticeState>`): queue/current typed `NoticeEvent` sealed kinds (`conflict`, `validationRejected`, `leftGroup`, `refreshFromServer`, etc.) with typed params (entity type, optional actorUserId, groupId/item key) — **never English strings in core**; UI formats via ARB (Phase 4).
  - **Outbox state rules (normative):** scopeKey = `profile:<uid>`, `group:<gid>`, `expense:<gid>:<id>`, `settlement:<gid>:<id>`, `comment:<gid>:<id>`, `group_member_add:<gid>:<uid>`, `group_member_mute:<gid>:<uid>`, `group_member_remove:<gid>:<uid>` (command-specific keys; distinct commands never coalesce; sequential `localSeq` orders add→mute→remove for same member). `localSeq` comes from **one global monotonic counter** in `local_meta.outbox_local_seq` incremented inside the same Drift transaction for every write to any outbox row; PushEngine drains ascending `localSeq` across all rows. Row has pending fields (`op`, `payload`, `baseVersion`, `opId`, `localSeq`) and an **attempt snapshot** (`inFlightLocalSeq`, `inFlightOpId`, `inFlightPayload`, `inFlightOp`, `inFlightBaseVersion`, plus `inFlight` flag for a request currently executing).
    1. **No existing row:** insert with next global `localSeq`, op `create|update|delete`, fresh pending `opId = uuidv7()`, `baseVersion` from request (null for create), attempt snapshot null.
    2. **Row exists:** always update pending fields: replace payload/op, bump global `localSeq`, generate fresh pending `opId`; preserve original `baseVersion` for updates (create edits stay op `create`, baseVersion null); delete replaces upsert. Pending `create` followed by local delete before any attempt removes local never-synced entity + outbox row (no network call). Existing attempt snapshot is untouched by local edits.
    3. **Send (PushEngine):** if row has a non-null attempt snapshot, resend that exact snapshot (`inFlightOpId` as Idempotency-Key); otherwise snapshot pending fields into `inFlight*` and send pending `opId`. Set `inFlight=true` during the call. This guarantees a timed-out/5xx/crashed request is replayed with the same key to learn whether the server committed, even if newer local edits arrived meanwhile.
    4. **Success:** apply returned server entity/version; if `pending.localSeq == attempt.localSeq` delete outbox row; else set `pending.baseVersion = returned version`, keep newer pending payload/op/localSeq and its fresh pending `opId`, clear attempt snapshot; next push sends the newer pending edit.
    5. **Transient failure (network/timeout/5xx):** clear only `inFlight` flag and **keep the attempt snapshot** for retry; increment attempts; `nextAttemptAt = now + backoff(2s,5s,15s,30s,60s)`; pending fields unchanged (unless local edits change them). On the next push, rule 3 resends the attempt snapshot first. After its success, rule 4 advances to pending with returned version.
    6. **Restart recovery:** on boot clear only `inFlight` flags; keep attempt snapshots and pending fields intact; next push resends attempt snapshot first (idempotent), then applies pending newer edit with server version.
    7. **Rejection of attempt snapshot (409/422/403/404):** drop the outbox row entirely (server wins; any coalesced newer pending edit is also discarded with a typed notice naming actor where known), restore server state (snapshot/getMe), never keep rejected payload. Delete already-deleted succeeds. `403 ForbiddenFailure`: drop row + typed notice (no retry). `401 AuthFailure`: trigger `AuthController` refresh/sign-out flow; do not drop row until auth resolves. `429 RateLimitedFailure`: keep row; set `nextAttemptAt = now + Retry-After` (fallback backoff); no drop.
    8. **Group member commands:** `addMember` writes `group_member_add` row with payload `{user_id}`; `setMuted` writes `group_member_mute` with `{muted}`; `leaveGroup/removeMember` writes `group_member_remove`; local membership rows update immediately (leave/remove set `leftAt`, add inserts active membership); `createGroup` locally creates group version 1 + owner member version 1 + outbox group create; server responses update local versions/pending semantics above.
  - **PushEngine endpoint/op table (table-driven tests):**
    - profile update → `PATCH /v1/me`; device registration is direct API (not outbox).
    - group create → `POST /v1/groups`; update → `PATCH /v1/groups/{id}`; delete → `DELETE /v1/groups/{id}?base_version=`.
    - group_member_add → `POST /v1/groups/{gid}/members` `{user_id}`; group_member_mute → `PATCH /v1/groups/{gid}/members/me` `{muted}`; group_member_remove → `DELETE /v1/groups/{gid}/members/{uid}` (own leave uses own userId).
    - expense create/update/delete → `/v1/expenses`; settlement create/update/delete → `/v1/settlements`; comment create → `/v1/expenses/{expenseId}/comments`, update/delete → `/v1/comments/{id}`.
  - **Rejection/failure policy:** `ConflictFailure` (409), `ValidationFailure` (422), `ForbiddenFailure` (403), `AlreadyExistsFailure`, or `MemberFailure`/`NotFoundFailure` (404 not_member) drop the outbox row (for membership rejection drop **all** pending outbox rows for that group and mark the group left/read-only locally; 403 drops row + typed notice). Emit typed `NoticeEvent` (conflict carries entity type + optional `actorUserId` from Problem `actor_id` + `currentVersion/currentDeleted`; core resolves actor display name only at UI from local profiles). Restore server state: 409/422/403 group-scoped entities call `GroupSnapshotRefresher.refresh(groupId)` (fetches `GET /v1/groups/{id}/snapshot` and applies atomically via Task 12 **without changing global cursor**; if network fails add groupId to `local_meta.resync_group_ids`); for profile 409/422 call `getMe` and apply; membership rejection no snapshot (mark left). Delete already-deleted success removes local/tombstone. `401` triggers auth refresh/sign-out flow; `429` keeps row and schedules `nextAttemptAt` from `Retry-After`. Implementation lives in `sync_policy.dart` pure decision functions (`coalesceOutbox`, `onPushSuccess`, `onPushFailure`, `onRejection`) returning actions, tested without I/O; engines execute actions.

- Tests:
  - Every `MutationWriter` method: table-driven test asserting local entity + outbox written atomically, rollback on induced Drift error, pending derived from outbox, `createSettlements` one transaction all-or-nothing, local fields (leftAt on leave/remove, group+owner v1 on create).
  - `coalesceOutbox` state table: create→edit stays op=create/baseVersion null, edit→edit, edit→delete, create→delete unsent drops local+row, edit while in flight keeps attempt snapshot + fresh pending opId, delete during in-flight create/update, failure after in-flight edit retains attempt snapshot, timed-out-after-commit + newer edit replays exact attempt with same opId and then sends newer payload with server version/fresh key, restart recovery (attempt snapshot preserved/resend first; stale inFlight flag cleared), global localSeq ordering across entities and command-specific group_member keys.
  - PushEngine table-driven endpoint/method/body/query mapping for every entity/op; idempotency key per entity and exact attempt snapshot reuse on retry; sequential global localSeq order; backoff fake timers (429 honors Retry-After; 403 drops + notice; 401 triggers refresh no drop); success clears/advances; delete tombstone; 409 drops row + refreshes snapshot (without cursor advance) + typed notice with actorUserId only; 422 restores snapshot + notice; 404 not_member marks group left/drops all group rows/notice; delete already deleted succeeds; resync_group_ids queued on refresh failure and consumed next sync; notice controller queue/dismiss; sync_policy 100% coverage.

- Steps: write failing tests → implement → `cd app && flutter test test/core/sync` PASS → commit `feat(app): add outbox and push engine`.

---

### Task 12: Bootstrap, pull engine, SSE connection, SyncController triggers and fallback polling

**Files:**
- Create: `app/lib/core/sync/pull_engine.dart`, `bootstrap_engine.dart`, `sync_controller.dart`, `sync_state.dart`, `triggers.dart`, `connectivity_gateway.dart`, `snapshot_loader.dart`; tests `app/test/core/sync/pull_engine_test.dart`, `bootstrap_test.dart`, `sync_controller_test.dart`; modify DB `writeSyncEntities`; consume `SseConnection` from Task 9 (no separate SSE client class here).

**Interfaces:**
- Consumes: Drift DAOs, `ApiClient` (incl `SseConnection` interface from Task 9), outbox/push engine, `connectivity_plus`, `TeiloClock`/`FakeClockTimers`/`FakeApi`/`FakeSseConnection`/`FakeConnectivity` (Task 2/9/10; `FakeConnectivity` created here), `AuthGateway`, `GroupSnapshotRefresher`.
- Produces:
  - `abstract interface class ConnectivityGateway { Stream<bool> get online; Future<bool> isOnline(); }` + `ConnectivityPlusGateway` + `app/test/support/fake_connectivity.dart`; `abstract interface class AppLinkListener { Stream<Uri> get links; Future<Uri?> initialLink(); Future<void> dispose(); }` (implemented by Phase 4 Task 1 `AppLinksService`; `parseAppLink` in Task 13); `abstract interface class SnapshotLoader { Future<SnapshotResponse> fetchGroupSnapshot(String groupId); }`.
  - `BootstrapEngine.ensureBootstrapped()`: keyed by `local_meta.bootstrap_done` (and `local_meta.user_id` mismatch/absent `cursor`): fetch `GET /v1/sync/bootstrap` **before** touching local data; then in **one Drift transaction** wipe synced entity tables (groups/members/profiles/expenses/payers/splits/settlements/comments/activities) + outbox, insert bootstrap entities, set `cursor`, `user_id` (overwrite to signed-in user on first boot/user switch), `bootstrap_done=true`; preserve `server_url`, `installation_id`, `cached_config`; preserve self profile `notificationPrefs` from local if present? always insert server `me` with its prefs; co-member `PublicProfile` rows need non-null email? local profile table requires `email` text; insert `''` email for co-members (never displayed; PublicProfile has no email). On fetch/transaction failure roll back and surface error/boot loading state; called by `BootController` after session restore before first app frame; empty bootstrap sets done; restarts skip when same user + done; user switch wipes + bootstraps. Tests populated/empty/crash rollback/restart/user-switch/prefs/email defaults.
  - `PullEngine.pullOnce()`: GET `/v1/sync?cursor=&limit=500`; apply **each page batch in one Drift transaction**: upsert/delete entities from `SyncChange` (`PublicProfile` updates never overwrite self email/prefs; group, group_member, expense+payers/splits or delete stub, settlement, comment, activity), cursor updated inside the same transaction. **Pending-safe apply:** within the transaction skip overwriting/deleting any local entity row that has a pending outbox row for that entity (row remains showing local optimistic state; cursor still advances; when outbox resolves success applies server response or conflict/snapshot refresh overrides after row drop) — test edit-during-sync. Handle 410 `CursorExpiredFailure`: fetch bootstrap first, then in **one Drift transaction** wipe synced tables + outbox (preserving local_meta `server_url`/`installation_id` and `cached_config`, then set `user_id`), apply bootstrap, set cursor + `bootstrap_done=true`; emit typed `NoticeEvent.refreshFromServer` (UI copy ARB); if fetch fails, do not wipe. Unknown group changes: `group_member` upsert for new group or expense/comment/settlement referencing missing group → fetch `GET /v1/groups/{id}/snapshot` once per group per pull batch (dedupe map), merge snapshot idempotently in one transaction; **skip snapshot** when the change is own `group_member` delete for an unknown group. Left/removed membership: map **own and others'** `group_member` delete change to setting `leftAt` on the synced row (never hard-delete the row); own delete marks group left locally; reject pending outbox rows for that group with typed notice; local history kept; no further pulls/pushes for that group. Loop pages while `has_more`.
  - `SyncController` (Riverpod `Notifier<SyncState>`; state `SyncStatus { idle, syncing, offline, retrying(reason) }` + `pendingCount` reactive from outbox watcher + `lastSyncedAt` + `bootstrapped`): triggers: `kick()` post-mutation; connectivity regained via `ConnectivityGateway.online`; app lifecycle resumed (`AppLifecycleState.resumed`); FCM data message `sync` callback; SSE `cursorEvents`; 30 s foreground fallback **only while `SseConnection.connected == false`, signed in, and app resumed**; manual `syncNow()`. Single-flight: triggers during a run coalesce into exactly one follow-up run. Each run: drain `resync_group_ids` through `GroupSnapshotRefresher.refresh` (clear each id on success), push outbox sequentially then pull; update status (`offline` when connectivity none / network failure, `retrying(reason)` for retryable server errors; no idle retry timer beyond fallback rule); on success `lastSyncedAt=clock.now()`, clear retry state; expose `ensureBootstrapped()` (called from boot) and `handleSseConnectionChanged(bool)`; fallback timer uses `ClockTimer` cancelled when SSE connected or app backgrounded. `SseConnection` from Task 9 supplies `cursorEvents`/`connected`; no duplicate SSE client here.
  - `GroupSnapshotRefresher.refresh(groupId)` used by Task 11: fetch `GET /v1/groups/{id}/snapshot` and apply in one Drift transaction (upsert/delete rows within the group incl memberships/profiles/expenses/settlements/comments/activity, **never updates the global `cursor`**; only pull/bootstrap transactions advance the cursor; snapshot rows for entities with pending outbox? caller drops rejected outbox row before refresh; skip pending entities to avoid overwriting newer pending edits and queue resync). On success remove groupId from `local_meta.resync_group_ids`; on fetch failure add groupId to `resync_group_ids` for next sync. Test: cursor 100, snapshot cursor 150 while a change seq 120 in another group is still pending → cursor stays 100 and seq 120 is pulled later.

- Tests:
  - Bootstrap: populated server → local DB populated + cursor + marker; empty; fetch failure leaves DB untouched; transaction failure mid-apply rollback; restart same user skip; different user wipes+reboot; signed-in boot gates frame until done.
  - Pull: applies all entity types/coalesced; soft-delete removes; unknown group triggers exactly one snapshot per group and merges; snapshot apply idempotent (twice same state); error mid-batch rolls back all rows + cursor unchanged (inject DAO failure); 410 cursor_expired fetches bootstrap first, preserves meta/config, wipes outbox, atomic replacement, typed notice, fetch failure no wipe; profile public data preserves self email/prefs; own + other group_member delete maps to leftAt (row retained); own left rejects pending group outbox rows with notice and no further group changes; skip snapshot for own delete unknown group; cursor_expired after outbox pending discards with typed notice; **edit-during-sync** pending local entity not overwritten by pull; GroupSnapshotRefresher never advances global cursor (old cursor 100/snapshot 150/pending seq 120 still pulled); resync_group_ids drained/cleared on next sync.
  - SyncController: trigger matrix (post-mutation, connectivity, resume, FCM, SSE, manual); single-flight + coalesced follow-up; SSE connected + fake-clock 5 min → zero fallback pulls; disconnected background → zero; disconnected foreground → 2 calls in 65 s; status transitions idle/syncing/offline/retrying; pending count updates; ensureBootstrapped integrated; resync queue drained.
  - Use Task 2/9/10/12 fakes where owned; no duplicate fakes.

- Steps: write failing tests → implement → `cd app && flutter test test/core/sync` PASS → commit `feat(app): add bootstrap and sync engine`.

---

### Task 13: Router shell, platform navigation, auth guard and deep-link map

**Files:**
- Create: `app/lib/app/router.dart`, `shell.dart`, `routes.dart`, `deeplinks.dart`, `auth_guard.dart`, placeholder screens under `app/lib/features/*/presentation/*_placeholder.dart`; tests `app/test/app/router_test.dart`, `shell_test.dart`, `deeplinks_test.dart`; modify `app.dart`.

**Interfaces:**
- Consumes: `go_router` 18.2.1, `IosLiquidGlassNav`, `AndroidKernBar`, `AuthController`/`BootController` (Task 10), `SyncController`, `app_links` service created in Phase 4 Task 1 (Task 13 defines parser/routes and a listener hook; Phase 4 Task 1 starts `AppLinks`).
- Produces:
  - `GoRouter createTeiloRouter({required Ref ref})` with `refreshListenable` wired to `AuthController`/`BootController` state changes so sign-in/sign-out/server-change/deep-link redirects re-run; `StatefulShellRoute.indexedStack` with four branches: Groups `/groups`, Friends `/friends`, Activity `/activity`, Account `/account`; pushed routes inside Groups branch: `/groups/:groupId` (query `?tab=balances|payments`), `/groups/:groupId/payments`, `/groups/:groupId/expenses/:expenseId`, `/groups/:groupId/settle`, `/groups/:groupId/stats`, `/groups/:groupId/settings`, `/groups/:groupId/members`; Friends `/friends/:userId`; Account `/account/profile`, `/account/notifications`, `/account/left-groups`, `/account/left-groups/:groupId`, `/account/about`, `/account/server`; auth `/welcome`, `/sign-in`, `/sign-up`, `/check-email`, `/forgot-password`, `/reset-password`, `/server`; invite `/invite/:token`, `/join/:token` (signed-in accept/preview) plus `/join-error`; `/boot` initial. Redirect guard: signed out → Welcome/Sign-in preserving `redirect` for invite deep links; signed in on auth route → `/groups`; boot loading holds splash until `AuthController` + `ensureBootstrapped` settle; server unreachable → Welcome/server error state. Placeholder tab screens named `GroupsPlaceholderScreen` etc replaced by Phase 4 tasks.
  - `AppShell`: chooses `IosLiquidGlassNav` on iOS and `AndroidKernBar` on Android; visible only on branch roots; pushed routes hide nav; tab taps switch branch; scroll condensing/hiding wired via scroll notifications per root; safe areas.
  - `parseAppLink(Uri)` mapping `teilo://` + universal links `/invite/:token`, `/join/:token`, `/auth/callback`, `/reset-password`, `/groups/:groupId`, `/groups/:groupId/payments?tab=`, `/groups/:groupId/expenses/:expenseId`, `/groups/:groupId/settings`, `/friends/:userId` → typed `AppLinkTarget`; `deepLinkForNotification(Map<String,String> data)` maps `type,group_id,expense_id,settlement_id` to group detail / expense detail / payments tab (settlement → `/groups/:groupId/payments`).
  - `main.dart` initializes bindings, loads boot/config/auth, `ProviderScope` overrides for tests, runs `TeiloApp` with `MaterialApp.router` dark-only theme from tokens, no Material splash; route `pageBuilder` uses `teiloPage` with `pageKey: ValueKey(path)` and platform transitions.
- Tests: initial `/boot`; signed-out redirects protected routes to Welcome; signed-in enters Groups; auth state change triggers redirect refresh; tab navigation preserves branch state; nav only branch roots, hidden on pushed placeholder route; iOS vs Android widget; condensed/hidden on scroll; parser table covers invite/join/reset/auth/groups/payments/settings/expense/friends query params; `deepLinkForNotification` covers settlement→payments, expense, group, unknown fallback; route params propagate; unknown route fallback; back navigation; router redirect resume of invite after sign-in.
- Steps: write failing tests → implement router/shell/deep links → `cd app && flutter test test/app` PASS → commit `feat(app): add router shell and navigation`.

---

### Task 14: Boot/sync integration harness and scripted fake API server

**Files:**
- Modify/Extend: `app/test/support/fake_auth_gateway.dart` (Task 10), `fake_api.dart`/`fake_sse_connection.dart` (Task 9), `fake_connectivity.dart` (Task 12), `fake_timers.dart` (Task 2) — extend with scripted responses/matching contracts only; `app/test/support/scripted_api_server.dart` (real `HttpServer` in Dart for Patrol/contract tests: config/auth/health/SSE/routes, records requests incl Idempotency-Key), `app/test/features` helpers; create first core integration test `app/test/integration/boot_sync_test.dart`.

**Interfaces:**
- Consumes: all core services + Task 2 fakes.
- Produces: `ScriptedApiServer` bound to `127.0.0.1:0`, exposes `baseUrl`, recorded requests, scripted status/body/SSE streams; `runWithFakeBackend` sets up temp/in-memory Drift + FakeAuthGateway + fake config + SyncController with fake timers; helpers for restart simulation (close/reopen SQLite file at temp path).
- Tests: `ScriptedApiServer` self-tests; core integration: boot signed out → sign in → bootstrap → create group via MutationWriter → outbox push to scripted server → entity version stored/outbox cleared; offline → local change → reconnect trigger → push → pull server change → UI watcher sees; conflict 409 → typed notice; SSE connected/disconnected fallback fake timers; no errors.
- Steps: write failing tests → implement harness → `cd app && flutter test test/support test/integration` PASS → commit `test(app): add sync test harness`.

---

### Task 15: App CI gate, build checks and docs

**Files:**
- Modify: `.github/workflows/ci.yml` `gate/app` (replace skip with real steps), `Makefile` app targets, `app/tools/check_licences.dart` + `app/tools/check_coverage.dart` (or Python scripts under `tools/`), `tools/tests/test_github_config.py`; create `app/assets/third_party_notices.json` (generated licence/notices data consumed by About); docs `docs/progress.md`, `docs/testing/strategy.md`, `docs/architecture.md`.

**Interfaces:**
- Consumes: all app code/tools.
- Produces:
  - `Makefile`: `app-get` (`flutter pub get`), `app-format` (`dart format --set-exit-if-changed .`), `app-analyze` (`flutter analyze --fatal-infos`), `app-generate` (`dart run build_runner build --delete-conflicting-outputs` + `flutter gen-l10n`), `app-test` (`flutter test --coverage` + coverage gate script), `app-goldens`, `app-build-android` (`flutter build apk --debug` and unsigned release build), `app-build-ios` (`flutter build ios --no-codesign` on macOS), `app-drift-check` (run generate + `git diff --exit-code`), `app-licence-check`.
  - Coverage script: requires exact pure files under `lib/core/money/`, `lib/core/ledger/`, `lib/core/sync/sync_policy.dart` achieve **100% line** (fails if a target path is missing, ignores `*.g.dart`/`*.freezed.dart`/`lib/l10n/generated/**`); overall `lib/` line coverage ≥ 85% using the same exclusion list and documented denominator; parses `coverage/lcov.info`; unit tests for the script.
  - Licence check: reads each resolved package's `LICENSE`/`LICENSE.*` (or `pubspec.lock` package metadata + committed SPDX map when metadata absent), reads bundled font OFL files and Lucide ISC licence; separates shipped runtime dependencies from dev-only; allowlist MIT/Apache-2.0/BSD-2-Clause/BSD-3-Clause/ISC/OFL-1.1; fails on unknown/missing; emits `app/assets/third_party_notices.json` (package/name/licence/source) consumed by About; fixture tests.
  - CI `gate/app`: Linux job setup Flutter version read from `.fvmrc` (pin actions by SHA), `make app-format app-analyze app-generate app-drift-check app-test app-goldens app-licence-check app-build-android`; macOS job `make app-build-ios`; ruleset check name stays `gate/app`; `tools/tests/test_github_config.py` verifies no skip/a@latest.
  - Update docs with app foundation status/commands; add `app/assets/third_party_notices.json` to bundled assets.
- Tests: `python3 -m unittest tools/tests/test_github_config.py`; coverage script unit tests (pass/fail/missing target); licence script fixture tests; run all Linux app checks locally; iOS build noted macOS CI; commit `ci: add app gates`.

---

## Phase 3 exit checklist

- [ ] `cd app && dart format --set-exit-if-changed . && flutter analyze --fatal-infos && flutter test --coverage` green; coverage gates enforced.
- [ ] Token literal lint passes; goldens committed for components (normal, reduced-motion, 200% text scale where applicable) for both platforms.
- [ ] Drift schema v1 snapshot committed and migration test passes; generated Drift/freezed/riverpod files committed and drift-checked.
- [ ] Money and ledger 100% covered; shared currency/split fixtures consumed.
- [ ] Outbox coalescing/in-flight, conflict/left rejection, pull atomicity/cursor_expired, unknown group snapshot, SSE/no-poll fallback and single-flight tests pass.
- [ ] Router shell chooses iOS Liquid Glass nav vs Android Kern bar, hides nav on pushed routes, guards auth/deep links.
- [ ] `gate/app` runs real checks; Android debug/release unsigned build and iOS no-codesign build configured; licence check passes.
