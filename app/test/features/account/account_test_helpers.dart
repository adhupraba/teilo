import 'dart:convert';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:teilo/core/api/models/accounts.dart' show NotificationPrefs;
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/sync/notice_controller.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/core/time/clock.dart';
import 'package:teilo/features/account/data/account_repository.dart';
import 'package:teilo/features/account/presentation/about_screen.dart';
import 'package:teilo/features/account/presentation/notification_settings_screen.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

import '../../support/pump.dart';
import '../groups/groups_test_helpers.dart';

/// Notification preferences with all six types enabled.
const NotificationPrefs allNotificationsOn = NotificationPrefs(
  expenseAdded: true,
  expenseUpdated: true,
  expenseDeleted: true,
  settlementRecorded: true,
  commentAdded: true,
  memberJoined: true,
);

/// Mutable sync controller used to exercise live Account sync status rows.
class MutableSyncController extends SyncController {
  /// Creates a controller returning the initial sync state.
  new(this._initial);

  SyncState _initial;

  /// Recorded manual sync triggers.
  final List<String> calls = <String>[];

  @override
  SyncState build() => _initial;

  /// Replaces the visible state.
  void emit(SyncState next) {
    _initial = next;
    state = next;
  }

  @override
  Future<void> kick() async {
    calls.add('kick');
  }

  @override
  Future<void> syncNow() async {
    calls.add('syncNow');
  }
}

/// Seeds the signed-in profile row with explicit account fields.
Future<void> seedAccountProfile(
  AppDatabase db, {
  String id = 'user-1',
  String email = 'alice@example.com',
  String displayName = 'Alice Lindqvist',
  int avatarColor = 0,
  String locale = 'en',
  NotificationPrefs? prefs,
  String? prefsJson,
  int version = 1,
  bool deleted = false,
}) {
  return db.profilesDao.upsertProfile(
    ProfilesCompanion.insert(
      id: id,
      email: email,
      displayName: displayName,
      avatarColor: avatarColor,
      locale: locale,
      notificationPrefs:
          prefsJson ?? jsonEncode((prefs ?? allNotificationsOn).toJson()),
      serverVersion: version,
      updatedAt: DateTime.utc(2026, 12, 19, 8),
      deleted: Value(deleted),
    ),
  );
}

/// Builds provider overrides shared by account widget and golden tests.
List<Override> accountOverrides({
  required AppDatabase db,
  required CurrencyCatalog catalog,
  TeiloClock? clock,
  SyncState syncState = const SyncState(),
  SyncController? syncController,
  PushPermissionStatus permission = PushPermissionStatus.granted,
  SystemSettingsOpener? settingsOpener,
  ExternalLinkOpener? linkOpener,
  String serverHost = 'api.teilo.app',
  Future<String> Function()? serverHostFuture,
  PackageInfo? packageInfo,
  bool devBuild = true,
  List<ThirdPartyNotice>? notices,
  bool overlayHosted = false,
  bool useDefaultPermissionReader = false,
  List<Override> extra = const <Override>[],
}) {
  return <Override>[
    appDatabaseProvider.overrideWithValue(db),
    noticeOverlayHostedProvider.overrideWithValue(overlayHosted),
    syncUserIdProvider.overrideWith((ref) => 'user-1'),
    syncClockProvider.overrideWithValue(clock ?? testGroupsClock()),
    syncControllerProvider.overrideWith(
      () => syncController ?? TestSyncController(syncState),
    ),
    currencyCatalogProvider.overrideWith((ref) => catalog),
    if (!useDefaultPermissionReader)
      pushPermissionStatusReaderProvider.overrideWithValue(
        () async => permission,
      ),
    systemSettingsOpenerProvider.overrideWithValue(
      settingsOpener ?? () async => true,
    ),
    externalLinkOpenerProvider.overrideWithValue(
      linkOpener ?? (uri) async => true,
    ),
    if (serverHostFuture != null)
      accountServerHostProvider.overrideWith((ref) => serverHostFuture())
    else
      accountServerHostProvider.overrideWith((ref) async => serverHost),
    if (packageInfo != null)
      packageInfoProvider.overrideWith((ref) async => packageInfo),
    aboutDevBuildProvider.overrideWithValue(devBuild),
    if (notices != null)
      thirdPartyNoticesProvider.overrideWith((ref) async => notices),
    ...extra,
  ];
}

/// Pumps a single account screen inside the Teilo test host.
Future<ProviderContainer> pumpAccountScreen(
  WidgetTester tester,
  Widget child, {
  required AppDatabase db,
  required CurrencyCatalog catalog,
  TeiloClock? clock,
  SyncState syncState = const SyncState(),
  SyncController? syncController,
  PushPermissionStatus permission = PushPermissionStatus.granted,
  SystemSettingsOpener? settingsOpener,
  ExternalLinkOpener? linkOpener,
  String serverHost = 'api.teilo.app',
  Future<String> Function()? serverHostFuture,
  PackageInfo? packageInfo,
  bool devBuild = true,
  List<ThirdPartyNotice>? notices,
  bool overlayHosted = false,
  bool useDefaultPermissionReader = false,
  List<Override> extra = const <Override>[],
  TargetPlatform platform = TargetPlatform.iOS,
  bool reducedMotion = false,
  double textScale = 1,
}) async {
  final container = ProviderContainer(
    overrides: accountOverrides(
      db: db,
      catalog: catalog,
      clock: clock,
      syncState: syncState,
      syncController: syncController,
      permission: permission,
      settingsOpener: settingsOpener,
      linkOpener: linkOpener,
      serverHost: serverHost,
      serverHostFuture: serverHostFuture,
      packageInfo: packageInfo,
      devBuild: devBuild,
      notices: notices,
      overlayHosted: overlayHosted,
      useDefaultPermissionReader: useDefaultPermissionReader,
      extra: extra,
    ),
  );
  addTearDown(() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.idle();
    container.dispose();
    await tester.idle();
    await tester.pump(const Duration(milliseconds: 1));
    await tester.idle();
  });
  debugDefaultTargetPlatformOverride = platform;
  addTearDown(() {
    debugDefaultTargetPlatformOverride = null;
  });
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: container,
      child: TeiloTestHost(
        platform: platform,
        textScale: textScale,
        reducedMotion: reducedMotion,
        child: child,
      ),
    ),
  );
  await tester.pumpAndSettle();
  return container;
}

/// Resolves the English localizations used by account tests.
AppLocalizations enL10n() => lookupAppLocalizations(const Locale('en'));

/// Waits for [predicate] while draining Drift stream deliveries.
Future<void> waitForAccount(
  bool Function() predicate, {
  int attempts = 400,
}) async {
  for (var index = 0; index < attempts; index++) {
    if (predicate()) {
      return;
    }
    await Future<void>.delayed(const Duration(milliseconds: 2));
  }
  fail('Timed out waiting for account state');
}

/// Supplies a fake package info version for About tests.
PackageInfo fakePackageInfo({String version = '0.1.0'}) {
  return PackageInfo(
    appName: 'Teilo',
    packageName: 'app.teilo.mobile',
    version: version,
    buildNumber: '1',
  );
}

/// A deterministic third-party notices fixture for About tests.
List<ThirdPartyNotice> sampleNotices() {
  return const <ThirdPartyNotice>[
    ThirdPartyNotice(
      kind: 'font',
      licence: 'OFL-1.1',
      name: 'Archivo',
      package: 'Archivo',
      source: 'assets/fonts/OFL-Archivo.txt',
    ),
    ThirdPartyNotice(
      kind: 'icons',
      licence: 'ISC',
      name: 'Lucide icons',
      package: 'Lucide',
      source: 'assets/licenses/Lucide-ISC.txt',
    ),
    ThirdPartyNotice(
      kind: 'package',
      licence: 'BSD-3-Clause',
      name: 'animations',
      package: 'animations',
      source: 'https://pub.dev/packages/animations',
      version: '3.0.0',
    ),
  ];
}
