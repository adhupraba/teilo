import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Locale, PlatformDispatcher;

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart'
    show
        LicenseEntry,
        LicenseEntryWithLineBreaks,
        LicenseRegistry,
        immutable,
        kReleaseMode,
        visibleForTesting;
import 'package:flutter/services.dart' show rootBundle;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:intl/intl.dart';
import 'package:package_info_plus/package_info_plus.dart';
import 'package:teilo/core/api/api.dart'
    show ApiClient, NetworkFailure, TimeoutFailure;
import 'package:teilo/core/api/models/models.dart'
    show NotificationPrefs, UpdateMeRequest;
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/config/server_host.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/money/money.dart';
import 'package:teilo/core/money/money_formatter.dart';
import 'package:teilo/core/sync/mutation_writer.dart';
import 'package:teilo/core/sync/notice_controller.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/time/clock.dart';
import 'package:teilo/core/time/system_clock.dart';
import 'package:teilo/features/groups/data/groups_repository.dart'
    show currencyCatalogProvider;
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Notification preferences with every push type enabled.
const NotificationPrefs defaultNotificationPrefs = NotificationPrefs(
  expenseAdded: true,
  expenseUpdated: true,
  expenseDeleted: true,
  settlementRecorded: true,
  commentAdded: true,
  memberJoined: true,
);

/// The six push notification types a profile can enable or disable.
enum NotificationType {
  /// Someone adds an expense.
  expenseAdded('expense_added'),

  /// Someone edits an expense.
  expenseUpdated('expense_updated'),

  /// Someone deletes an expense.
  expenseDeleted('expense_deleted'),

  /// Someone records a settlement.
  settlementRecorded('settlement_recorded'),

  /// Someone comments on an expense.
  commentAdded('comment_added'),

  /// Someone joins a group.
  memberJoined('member_joined');

  /// Creates a notification type with its stable JSON key.
  new(this.key);

  /// Stable JSON key used in `notification_prefs`.
  final String key;
}

/// Parses stored notification preference JSON, defaulting every type to on.
NotificationPrefs notificationPrefsFromJson(String raw) {
  try {
    final decoded = jsonDecode(raw);
    if (decoded is! Map) {
      return defaultNotificationPrefs;
    }
    bool read(String key) {
      final value = decoded[key];
      return value is! bool || value;
    }

    return NotificationPrefs(
      expenseAdded: read('expense_added'),
      expenseUpdated: read('expense_updated'),
      expenseDeleted: read('expense_deleted'),
      settlementRecorded: read('settlement_recorded'),
      commentAdded: read('comment_added'),
      memberJoined: read('member_joined'),
    );
  } on Object {
    return defaultNotificationPrefs;
  }
}

/// Returns [prefs] with [type] toggled to [enabled].
NotificationPrefs notificationPrefsWith(
  NotificationPrefs prefs,
  NotificationType type,
  bool enabled,
) {
  return switch (type) {
    NotificationType.expenseAdded => prefs.copyWith(expenseAdded: enabled),
    NotificationType.expenseUpdated => prefs.copyWith(expenseUpdated: enabled),
    NotificationType.expenseDeleted => prefs.copyWith(expenseDeleted: enabled),
    NotificationType.settlementRecorded => prefs.copyWith(
      settlementRecorded: enabled,
    ),
    NotificationType.commentAdded => prefs.copyWith(commentAdded: enabled),
    NotificationType.memberJoined => prefs.copyWith(memberJoined: enabled),
  };
}

/// Number of enabled push notification types in [prefs].
int enabledNotificationTypeCount(NotificationPrefs prefs) {
  return <bool>[
    prefs.expenseAdded,
    prefs.expenseUpdated,
    prefs.expenseDeleted,
    prefs.settlementRecorded,
    prefs.commentAdded,
    prefs.memberJoined,
  ].where((enabled) => enabled).length;
}

/// Cached own profile with parsed notification preferences.
@immutable
class AccountProfileData {
  /// Creates an account profile read model.
  const new({required this.profile, required this.prefs});

  /// Underlying local profile row.
  final Profile profile;

  /// Parsed notification preferences.
  final NotificationPrefs prefs;

  /// Number of enabled push notification types.
  int get enabledTypes => enabledNotificationTypeCount(prefs);
}

/// One active group with the caller's mute flag for Notification settings.
@immutable
class AccountNotificationGroup {
  /// Creates a notification group read model.
  const new({required this.group, required this.muted});

  /// Active group row.
  final Group group;

  /// Whether the caller muted push notifications for this group.
  final bool muted;
}

/// Live counts shown in the Account Notifications summary row.
@immutable
class AccountNotificationsSummary {
  /// Creates a summary of enabled push types and muted groups.
  const new({required this.typesOn, required this.mutedGroups});

  /// Number of enabled push types (`0..6`).
  final int typesOn;

  /// Number of active muted groups.
  final int mutedGroups;
}

/// One row on the Left groups list.
@immutable
class LeftGroupRowData {
  /// Creates a left-group row read model.
  const new({
    required this.id,
    required this.name,
    required this.currencyCode,
    required this.currency,
    required this.icon,
    required this.color,
    required this.lastActivityLine,
    required this.dateLabel,
    required this.metaLine,
    required this.lastActivityDate,
    required this.updatedAt,
    required this.leftAt,
  });

  /// Group identifier.
  final String id;

  /// Group display name.
  final String name;

  /// ISO 4217 currency code for the group.
  final String currencyCode;

  /// Resolved currency metadata.
  final Currency currency;

  /// Curated icon key, or empty for the monogram fallback.
  final String icon;

  /// Group accent colour index.
  final int color;

  /// Latest activity sentence.
  final String lastActivityLine;

  /// Local relative or short date label.
  final String dateLabel;

  /// Mono metadata line: currency · members · date.
  final String metaLine;

  /// Latest activity plain date (`YYYY-MM-DD`), or null when empty.
  final String? lastActivityDate;

  /// Last update timestamp used for stable sorting.
  final DateTime updatedAt;

  /// When the signed-in user left the group.
  final DateTime? leftAt;
}

/// One bundled third-party notice entry from `third_party_notices.json`.
@immutable
class ThirdPartyNotice {
  /// Creates a third-party notice entry.
  const new({
    required this.kind,
    required this.licence,
    required this.name,
    required this.package,
    required this.source,
    this.version,
  });

  /// Parses one JSON notice entry.
  factory fromJson(Map<String, dynamic> json) {
    final version = json['version'];
    return ThirdPartyNotice(
      kind: json['kind'] as String? ?? '',
      licence: json['licence'] as String? ?? '',
      name: json['name'] as String? ?? '',
      package: json['package'] as String? ?? '',
      source: json['source'] as String? ?? '',
      version: version is String && version.isNotEmpty ? version : null,
    );
  }

  /// Notice kind (`font`, `icons` or `package`).
  final String kind;

  /// SPDX licence identifier.
  final String licence;

  /// Display name.
  final String name;

  /// Package or asset group name.
  final String package;

  /// Source URL or bundled licence asset path.
  final String source;

  /// Package version, when provided.
  final String? version;

  /// Whether this entry is a bundled font or icon notice.
  bool get isFontOrIcon => kind != 'package';

  /// Whether [source] is an external HTTP(S) link.
  bool get hasExternalSource {
    return source.startsWith('https://') || source.startsWith('http://');
  }
}

/// Static About screen read model.
@immutable
class AccountAboutInfo {
  /// Creates About screen information.
  const new({
    required this.version,
    required this.devBuild,
    required this.serverHost,
    required this.notices,
  });

  /// App version from `package_info_plus`.
  final String version;

  /// Whether this is a non-release build.
  final bool devBuild;

  /// Current server host label.
  final String serverHost;

  /// Licensed third-party notices loaded from the bundled JSON asset.
  final List<ThirdPartyNotice> notices;
}

/// Local-first repository backing Account, Profile, Notifications, Left groups
/// and About.
class AccountRepository {
  /// Creates an account repository for the signed-in user.
  new({
    required this._db,
    required this._userId,
    required this._writer,
    required this._apiClient,
    required this._signOut,
    required this._enqueueNotice,
    required this._attachedServerUrl,
    void Function(bool Function(NoticeEvent event))? removeNotices,
    TeiloClock? clock,
  }) : _removeNotices = removeNotices ?? ((_) {}),
       _clock = clock ?? const SystemClock();

  final AppDatabase _db;
  final String _userId;
  final MutationWriter _writer;
  final ApiClient? Function() _apiClient;
  final Future<void> Function() _signOut;
  final void Function(NoticeEvent event) _enqueueNotice;
  final void Function(bool Function(NoticeEvent event)) _removeNotices;
  final String Function() _attachedServerUrl;
  final TeiloClock _clock;

  /// Watches the signed-in user's cached profile and parsed preferences.
  Stream<AccountProfileData?> watchProfile() {
    return _db.profilesDao.watchProfile(_userId).map((row) {
      if (row == null) {
        return null;
      }
      return AccountProfileData(
        profile: row,
        prefs: notificationPrefsFromJson(row.notificationPrefs),
      );
    });
  }

  /// Watches active groups with the caller's mute flag, excluding left groups.
  Stream<List<AccountNotificationGroup>> watchNotificationGroups() {
    final query =
        _db.select(_db.groups).join([
            innerJoin(
              _db.groupMembers,
              _db.groupMembers.groupId.equalsExp(_db.groups.id),
            ),
          ])
          ..where(
            _db.groups.deleted.equals(false) &
                _db.groupMembers.userId.equals(_userId) &
                _db.groupMembers.leftAt.isNull(),
          )
          ..orderBy([
            OrderingTerm.asc(_db.groups.name),
            OrderingTerm.asc(_db.groups.id),
          ]);
    return query.watch().map((rows) {
      return rows
          .map((row) {
            return AccountNotificationGroup(
              group: row.readTable(_db.groups),
              muted: row.readTable(_db.groupMembers).muted,
            );
          })
          .toList(growable: false);
    });
  }

  /// Locally saves the caller's profile and queues the full version-gated
  /// profile update request in one outbox transaction.
  Future<void> saveProfile({
    required String displayName,
    required int avatarColor,
  }) async {
    final trimmed = displayName.trim();
    if (trimmed.isEmpty || trimmed.runes.length > 80) {
      throw ArgumentError.value(
        displayName,
        'displayName',
        'Display name must be 1–80 characters.',
      );
    }
    final existing = await _db.profilesDao.getProfile(_userId);
    if (existing == null) {
      throw StateError('Unknown profile $_userId');
    }
    final request = UpdateMeRequest(
      displayName: trimmed,
      avatarColor: avatarColor,
      locale: existing.locale.isEmpty ? 'en' : existing.locale,
      notificationPrefs: notificationPrefsFromJson(existing.notificationPrefs),
      baseVersion: existing.serverVersion,
    );
    await _writer.upsertProfile(request);
  }

  /// Locally toggles one push type and queues the full profile update DTO.
  Future<void> setNotificationType(NotificationType type, bool enabled) async {
    final existing = await _db.profilesDao.getProfile(_userId);
    if (existing == null) {
      throw StateError('Unknown profile $_userId');
    }
    final prefs = notificationPrefsFromJson(existing.notificationPrefs);
    final next = notificationPrefsWith(prefs, type, enabled);
    final request = UpdateMeRequest(
      displayName: existing.displayName,
      avatarColor: existing.avatarColor,
      locale: existing.locale.isEmpty ? 'en' : existing.locale,
      notificationPrefs: next,
      baseVersion: existing.serverVersion,
    );
    await _writer.upsertProfile(request);
  }

  /// Locally toggles the caller's own mute flag for [groupId] and queues the
  /// group-member mute command.
  Future<void> setGroupMuted(String groupId, bool muted) {
    return _writer.setMuted(groupId, muted);
  }

  /// Deletes the account on the server, wiping local state only after a 2xx
  /// response. Offline and server errors keep the session and local data.
  Future<void> deleteAccount() async {
    final client = _apiClient();
    if (client == null) {
      _enqueueNotice(const NoticeEvent.accountDeleteFailed());
      throw StateError('API client is not attached.');
    }
    try {
      await client.deleteMe();
    } on Object catch (error) {
      final offline = error is NetworkFailure || error is TimeoutFailure;
      _enqueueNotice(NoticeEvent.accountDeleteFailed(offline: offline));
      rethrow;
    }
    await _signOut();
    _removeNotices((event) => event is AccountDeleteFailedNotice);
    _enqueueNotice(const NoticeEvent.accountDeleted());
  }

  /// Resolves the current server host label from the attached URL, local meta
  /// or [fallbackUrl], in that order.
  Future<String> resolveServerHost(String fallbackUrl) async {
    final attached = _attachedServerUrl();
    var raw = attached;
    if (raw.isEmpty) {
      raw = await _db.localMetaDao.get(LocalMetaKeys.serverUrl) ?? '';
    }
    if (raw.isEmpty) {
      raw = fallbackUrl;
    }
    return serverHostLabel(raw);
  }

  /// Watches non-deleted left groups with latest activity and metadata.
  ///
  /// [locale] defaults to the current device locale normalised to a locale
  /// supported by the app; labels and dates use that locale rather than a
  /// hardcoded English one.
  Stream<List<LeftGroupRowData>> watchLeftGroups(
    CurrencyCatalog catalog, {
    Locale? locale,
    AppLocalizations? localizations,
  }) {
    final resolved = locale ?? appLocaleFor(PlatformDispatcher.instance.locale);
    final l10n = localizations ?? lookupAppLocalizations(resolved);
    final formatLocale = intlLocaleTag(resolved);
    final groupsStream = (_db.select(
      _db.groups,
    )..where((row) => row.deleted.equals(false))).watch();
    final membersStream = _db.select(_db.groupMembers).watch();
    final profilesStream = _db.profilesDao.watchProfiles();
    final expensesStream = (_db.select(
      _db.expenses,
    )..where((row) => row.deleted.equals(false))).watch();
    final payersStream = _db.select(_db.expensePayers).watch();
    final settlementsStream = (_db.select(
      _db.settlements,
    )..where((row) => row.deleted.equals(false))).watch();
    return _combineLatest<List<LeftGroupRowData>>(
      <Stream<Object?>>[
        groupsStream,
        membersStream,
        profilesStream,
        expensesStream,
        payersStream,
        settlementsStream,
      ],
      (values) {
        return _buildLeftGroups(
          catalog: catalog,
          l10n: l10n,
          formatLocale: formatLocale,
          groups: values[0]! as List<Group>,
          memberships: values[1]! as List<GroupMember>,
          profiles: values[2]! as List<Profile>,
          expenses: values[3]! as List<Expense>,
          payers: values[4]! as List<ExpensePayer>,
          settlements: values[5]! as List<Settlement>,
        );
      },
    );
  }

  List<LeftGroupRowData> _buildLeftGroups({
    required CurrencyCatalog catalog,
    required AppLocalizations l10n,
    required String formatLocale,
    required List<Group> groups,
    required List<GroupMember> memberships,
    required List<Profile> profiles,
    required List<Expense> expenses,
    required List<ExpensePayer> payers,
    required List<Settlement> settlements,
  }) {
    final profilesById = <String, Profile>{
      for (final profile in profiles)
        if (!profile.deleted) profile.id: profile,
    };
    final membersByGroup = <String, List<GroupMember>>{};
    for (final member in memberships) {
      membersByGroup
          .putIfAbsent(member.groupId, () => <GroupMember>[])
          .add(member);
    }
    final expensesByGroup = <String, List<Expense>>{};
    for (final expense in expenses) {
      expensesByGroup
          .putIfAbsent(expense.groupId, () => <Expense>[])
          .add(expense);
    }
    final settlementsByGroup = <String, List<Settlement>>{};
    for (final settlement in settlements) {
      settlementsByGroup
          .putIfAbsent(settlement.groupId, () => <Settlement>[])
          .add(settlement);
    }
    final payersByExpense = <String, Map<String, int>>{};
    for (final payer in payers) {
      payersByExpense.putIfAbsent(
        payer.expenseId,
        () => <String, int>{},
      )[payer.userId] = payer.amountMinor;
    }
    final now = _clock.now().toLocal();
    final today = DateTime(now.year, now.month, now.day);
    final rows = <LeftGroupRowData>[];
    for (final group in groups) {
      final groupMembers = membersByGroup[group.id] ?? const <GroupMember>[];
      GroupMember? ownMembership;
      for (final member in groupMembers) {
        if (member.userId == _userId) {
          ownMembership = member;
          break;
        }
      }
      if (ownMembership == null || ownMembership.leftAt == null) {
        continue;
      }
      final displayMembers = <GroupMember>[
        ...groupMembers.where((member) => member.leftAt == null),
        ownMembership,
      ];
      final currency =
          catalog.lookup(group.currency) ??
          Currency(
            code: group.currency,
            name: group.currency,
            symbol: group.currency,
            exponent: 2,
          );
      final groupExpenses = expensesByGroup[group.id] ?? const <Expense>[];
      final groupSettlements =
          settlementsByGroup[group.id] ?? const <Settlement>[];
      final latest = _latestActivity(groupExpenses, groupSettlements);
      final String lastLine;
      final String dateLabel;
      final String? lastActivityDate;
      if (latest == null) {
        lastLine = l10n.groupsNoExpensesYet;
        dateLabel = l10n.groupsMetaNew;
        lastActivityDate = null;
      } else {
        lastActivityDate = latest.date;
        dateLabel = _dateLabel(latest.date, l10n, today, formatLocale);
        lastLine = _latestLine(
          latest: latest,
          currency: currency,
          payersByExpense: payersByExpense,
          profiles: profilesById,
          l10n: l10n,
          formatLocale: formatLocale,
        );
      }
      rows.add(
        LeftGroupRowData(
          id: group.id,
          name: group.name,
          currencyCode: group.currency,
          currency: currency,
          icon: group.icon,
          color: group.color,
          lastActivityLine: lastLine,
          dateLabel: dateLabel,
          metaLine:
              '${group.currency} · '
              '${l10n.groupsMemberCount(displayMembers.length)} · $dateLabel',
          lastActivityDate: lastActivityDate,
          updatedAt: group.updatedAt,
          leftAt: ownMembership.leftAt,
        ),
      );
    }
    rows.sort((first, second) {
      final firstDate = first.lastActivityDate;
      final secondDate = second.lastActivityDate;
      if (firstDate == null && secondDate != null) {
        return 1;
      }
      if (firstDate != null && secondDate == null) {
        return -1;
      }
      if (firstDate != null && secondDate != null) {
        final byDate = secondDate.compareTo(firstDate);
        if (byDate != 0) {
          return byDate;
        }
      }
      final byUpdated = second.updatedAt.compareTo(first.updatedAt);
      if (byUpdated != 0) {
        return byUpdated;
      }
      return first.id.compareTo(second.id);
    });
    return List<LeftGroupRowData>.unmodifiable(rows);
  }

  _LatestActivity? _latestActivity(
    List<Expense> expenses,
    List<Settlement> settlements,
  ) {
    _LatestActivity? best;
    for (final expense in expenses) {
      final candidate = _LatestActivity(
        date: expense.expenseDate,
        updatedAt: expense.updatedAt,
        id: expense.id,
        expense: expense,
      );
      if (best == null || candidate.isAfter(best)) {
        best = candidate;
      }
    }
    for (final settlement in settlements) {
      final candidate = _LatestActivity(
        date: settlement.settlementDate,
        updatedAt: settlement.updatedAt,
        id: settlement.id,
        settlement: settlement,
      );
      if (best == null || candidate.isAfter(best)) {
        best = candidate;
      }
    }
    return best;
  }

  String _latestLine({
    required _LatestActivity latest,
    required Currency currency,
    required Map<String, Map<String, int>> payersByExpense,
    required Map<String, Profile> profiles,
    required AppLocalizations l10n,
    required String formatLocale,
  }) {
    if (latest.expense != null) {
      final expense = latest.expense!;
      final payers = payersByExpense[expense.id] ?? const <String, int>{};
      final payerIds =
          payers.entries
              .where((entry) => entry.value > 0)
              .map((entry) => entry.key)
              .toList()
            ..sort();
      final payerNames = payerIds.isEmpty
          ? l10n.groupsUnknownMember
          : payerIds
                .map((id) => _displayName(id, profiles, l10n, lower: false))
                .join(' & ');
      final amount = MoneyFormatter.format(
        Money(minorUnits: expense.amountMinor.abs(), currency: currency),
        locale: formatLocale,
      );
      return l10n.groupsActivityExpenseLine(
        payerNames,
        amount,
        expense.description,
      );
    }
    final settlement = latest.settlement!;
    final from = _displayName(
      settlement.fromUserId,
      profiles,
      l10n,
      lower: false,
    );
    final to = _displayName(settlement.toUserId, profiles, l10n, lower: true);
    final amount = MoneyFormatter.format(
      Money(minorUnits: settlement.amountMinor.abs(), currency: currency),
      locale: formatLocale,
    );
    return l10n.groupsActivitySettlementLine(from, to, amount);
  }

  String _displayName(
    String userId,
    Map<String, Profile> profiles,
    AppLocalizations l10n, {
    required bool lower,
  }) {
    if (userId == _userId) {
      return lower ? l10n.groupsYouLowerName : l10n.groupsYouName;
    }
    final profile = profiles[userId];
    if (profile != null && profile.displayName.isNotEmpty) {
      return profile.displayName;
    }
    return l10n.groupsUnknownMember;
  }

  String _dateLabel(
    String raw,
    AppLocalizations l10n,
    DateTime today,
    String formatLocale,
  ) {
    final parsed = DateTime.tryParse(raw);
    if (parsed == null) {
      return raw;
    }
    final date = DateTime(parsed.year, parsed.month, parsed.day);
    final diff = today.difference(date).inDays;
    if (diff == 0) {
      return l10n.dateToday;
    }
    if (diff == 1) {
      return l10n.dateYesterday;
    }
    return DateFormat('d MMM', formatLocale).format(date);
  }
}

/// Normalises [deviceLocale] to a locale supported by the app's ARB catalogue.
Locale appLocaleFor(Locale deviceLocale) {
  return deviceLocale.languageCode == 'en' ? deviceLocale : const Locale('en');
}

/// Formats [locale] as an underscore-separated Intl locale tag (`en_US`).
String intlLocaleTag(Locale locale) {
  return locale.toLanguageTag().replaceAll('-', '_');
}

class _LatestActivity {
  const new({
    required this.date,
    required this.updatedAt,
    required this.id,
    this.expense,
    this.settlement,
  });

  final String date;
  final DateTime updatedAt;
  final String id;
  final Expense? expense;
  final Settlement? settlement;

  bool isAfter(_LatestActivity other) {
    final byDate = date.compareTo(other.date);
    if (byDate != 0) {
      return byDate > 0;
    }
    final byUpdated = updatedAt.compareTo(other.updatedAt);
    if (byUpdated != 0) {
      return byUpdated > 0;
    }
    return id.compareTo(other.id) > 0;
  }
}

Stream<T> _combineLatest<T>(
  List<Stream<Object?>> streams,
  T Function(List<Object?> values) combine,
) {
  late StreamController<T> controller;
  final latest = List<Object?>.filled(streams.length, null);
  final hasValue = List<bool>.filled(streams.length, false);
  final subscriptions = <StreamSubscription<Object?>>[];
  var doneCount = 0;

  controller = StreamController<T>(
    onListen: () {
      for (var index = 0; index < streams.length; index++) {
        subscriptions.add(
          streams[index].listen(
            (value) {
              latest[index] = value;
              hasValue[index] = true;
              if (hasValue.every((ready) => ready)) {
                controller.add(combine(List<Object?>.of(latest)));
              }
            },
            onError: controller.addError,
            onDone: () {
              doneCount++;
              if (doneCount == streams.length) {
                unawaited(controller.close());
              }
            },
          ),
        );
      }
    },
    onCancel: () async {
      for (final subscription in subscriptions) {
        await subscription.cancel();
      }
    },
  );
  return controller.stream;
}

/// Provides the account repository wired to Drift, outbox and session state.
final Provider<AccountRepository> accountRepositoryProvider =
    Provider.autoDispose<AccountRepository>((ref) {
      final db = ref.watch(appDatabaseProvider);
      final userId = ref.watch(syncUserIdProvider);
      final writer = ref.watch(mutationWriterProvider);
      final clock = ref.watch(syncClockProvider);
      final authController = ref.read(authControllerProvider.notifier);
      final bootController = ref.read(bootControllerProvider.notifier);
      final noticeController = ref.read(noticeControllerProvider.notifier);
      return AccountRepository(
        db: db,
        userId: userId,
        writer: writer,
        clock: clock,
        apiClient: authController.apiClient,
        signOut: () => bootController.completeSignOut(discardPending: true),
        enqueueNotice: noticeController.enqueue,
        removeNotices: noticeController.removeWhere,
        attachedServerUrl: () => authController.serverUrl() ?? '',
      );
    });

/// Provides the app-supported locale for local Account formatting.
final Provider<Locale> appLocaleProvider = Provider<Locale>((ref) {
  return appLocaleFor(PlatformDispatcher.instance.locale);
});

/// Watches the signed-in user's profile and parsed notification preferences.
final StreamProvider<AccountProfileData?> accountProfileProvider =
    StreamProvider.autoDispose<AccountProfileData?>((ref) {
      return ref.watch(accountRepositoryProvider).watchProfile();
    });

/// Watches active groups with the caller's mute flag.
final StreamProvider<List<AccountNotificationGroup>>
accountNotificationGroupsProvider =
    StreamProvider.autoDispose<List<AccountNotificationGroup>>((ref) {
      return ref.watch(accountRepositoryProvider).watchNotificationGroups();
    });

/// Watches live counts for the Account Notifications summary row.
final Provider<AccountNotificationsSummary?> accountSummaryProvider =
    Provider.autoDispose<AccountNotificationsSummary?>((ref) {
      final profile = ref.watch(accountProfileProvider).value;
      final groups = ref.watch(accountNotificationGroupsProvider).value;
      if (profile == null || groups == null) {
        return null;
      }
      return AccountNotificationsSummary(
        typesOn: profile.enabledTypes,
        mutedGroups: groups.where((group) => group.muted).length,
      );
    });

/// Watches left groups with latest activity lines and metadata.
final StreamProvider<List<LeftGroupRowData>> accountLeftGroupsProvider =
    StreamProvider.autoDispose<List<LeftGroupRowData>>((ref) async* {
      final repository = ref.watch(accountRepositoryProvider);
      final locale = ref.watch(appLocaleProvider);
      final catalog = await ref.watch(currencyCatalogProvider.future);
      if (!ref.mounted) {
        return;
      }
      yield* repository.watchLeftGroups(catalog, locale: locale);
    });

/// Resolves the current server host label for Account and About.
final FutureProvider<String> accountServerHostProvider =
    FutureProvider.autoDispose<String>((ref) {
      final repository = ref.watch(accountRepositoryProvider);
      final fallback = ref.watch(apiBaseUrlProvider);
      return repository.resolveServerHost(fallback);
    });

/// Provides platform package info for the About screen.
final FutureProvider<PackageInfo> packageInfoProvider =
    FutureProvider<PackageInfo>((ref) => PackageInfo.fromPlatform());

/// Loads bundled third-party notices from the app asset.
Future<List<ThirdPartyNotice>> loadThirdPartyNotices() async {
  final raw = await rootBundle.loadString(
    'assets/third_party_notices.json',
    cache: false,
  );
  final decoded = jsonDecode(raw);
  if (decoded is! Map) {
    return const <ThirdPartyNotice>[];
  }
  final notices = decoded['notices'];
  if (notices is! List) {
    return const <ThirdPartyNotice>[];
  }
  return notices
      .whereType<Map<Object?, Object?>>()
      .map(
        (entry) => ThirdPartyNotice.fromJson(Map<String, dynamic>.from(entry)),
      )
      .toList(growable: false);
}

/// Loads bundled third-party notices from the app asset.
final FutureProvider<List<ThirdPartyNotice>> thirdPartyNoticesProvider =
    FutureProvider<List<ThirdPartyNotice>>((ref) => loadThirdPartyNotices());

bool _thirdPartyNoticesRegistered = false;

/// Registers bundled font/icon licence texts and notice metadata entries in
/// Flutter's [LicenseRegistry] once per process for the in-app licence page.
void registerThirdPartyLicenseNotices() {
  if (_thirdPartyNoticesRegistered) {
    return;
  }
  _thirdPartyNoticesRegistered = true;
  LicenseRegistry.addLicense(_thirdPartyLicenseEntries);
}

/// Resets the registration guard for tests that reset [LicenseRegistry].
@visibleForTesting
void resetThirdPartyLicenseNoticesRegistrationForTest() {
  _thirdPartyNoticesRegistered = false;
}

Stream<LicenseEntry> _thirdPartyLicenseEntries() async* {
  final notices = await loadThirdPartyNotices();
  for (final notice in notices) {
    final package = notice.package.isNotEmpty ? notice.package : notice.name;
    final text = await _thirdPartyLicenseText(notice);
    yield LicenseEntryWithLineBreaks(<String>[package], text);
  }
}

Future<String> _thirdPartyLicenseText(ThirdPartyNotice notice) async {
  if (notice.isFontOrIcon && notice.source.isNotEmpty) {
    try {
      return await rootBundle.loadString(notice.source, cache: false);
    } on Object {
      // Fall back to the metadata block when a bundled notice is unreadable.
    }
  }
  final version = notice.version;
  final buffer = StringBuffer()
    ..writeln(version == null ? notice.name : '${notice.name} $version')
    ..writeln('Licence: ${notice.licence}');
  if (notice.source.isNotEmpty) {
    buffer.writeln('Source: ${notice.source}');
  }
  return buffer.toString().trim();
}

/// Whether the About screen should show the `dev build · host` line.
final Provider<bool> aboutDevBuildProvider = Provider<bool>(
  (ref) => !kReleaseMode,
);

/// Resolves About screen version, build condition, host and notices.
final FutureProvider<AccountAboutInfo> aboutInfoProvider =
    FutureProvider.autoDispose<AccountAboutInfo>((ref) async {
      final devBuild = ref.watch(aboutDevBuildProvider);
      registerThirdPartyLicenseNotices();
      final infoFuture = ref.watch(packageInfoProvider.future);
      final noticesFuture = ref.watch(thirdPartyNoticesProvider.future);
      final hostFuture = ref.watch(accountServerHostProvider.future);
      final info = await infoFuture;
      final notices = await noticesFuture;
      final host = await hostFuture;
      return AccountAboutInfo(
        version: info.version,
        devBuild: devBuild,
        serverHost: host,
        notices: notices,
      );
    });
