import 'dart:async';
import 'dart:convert';
import 'dart:ui' show Locale;

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart'
    show ProviderFamily, StreamProviderFamily;
import 'package:intl/intl.dart';
import 'package:teilo/core/api/api.dart' show ApiClient;
import 'package:teilo/core/api/failures.dart' show NetworkFailure;
import 'package:teilo/core/api/models/models.dart'
    as models
    show Activity, ActivityListResponse;
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/money/money.dart';
import 'package:teilo/core/money/money_formatter.dart';
import 'package:teilo/core/sync/sync_applier.dart' show activityCompanionFor;
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/time/clock.dart';
import 'package:teilo/features/common/presentation/activity_pager.dart';
import 'package:teilo/features/groups/data/groups_repository.dart'
    show currencyCatalogProvider;
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Signed subline tone on an Activity row.
enum ActivitySubTone {
  /// Positive amount effect on the viewer (acid).
  positive,

  /// Negative amount effect on the viewer (rose).
  negative,

  /// Neutral status label such as `Square` or `Not involved`.
  neutral,

  /// Pending settlement label (signal).
  pending,
}

/// Deep-link target when an Activity row is tapped.
enum ActivityRowTarget {
  /// Group detail root.
  group,

  /// Expense detail.
  expense,

  /// Group detail Payments tab.
  payments,
}

/// One active group shown as a filter chip on the Activity tab.
@immutable
class ActivityGroupFilterData {
  /// Creates a group filter chip model.
  const new({required this.id, required this.name});

  /// Group identifier.
  final String id;

  /// Group display name.
  final String name;
}

/// One rendered activity feed row with resolved copy and deep-link target.
@immutable
class ActivityFeedRowData {
  /// Creates an activity feed row.
  const new({
    required this.id,
    required this.groupId,
    required this.type,
    required this.createdAt,
    required this.groupName,
    required this.actorId,
    required this.actorName,
    required this.actorInitials,
    required this.primaryText,
    required this.metaText,
    required this.target,
    this.actorAvatarColor,
    this.amountText,
    this.subText,
    this.subTone = ActivitySubTone.neutral,
    this.pending = false,
    this.expenseId,
    this.settlementId,
  });

  /// Stable row identity (activity id or pending settlement key).
  final String id;

  /// Owning group id.
  final String groupId;

  /// Server activity type code.
  final String type;

  /// UTC activity timestamp.
  final DateTime createdAt;

  /// Owning group display name.
  final String groupName;

  /// Actor user id.
  final String actorId;

  /// Resolved actor display name (`You`, profile name or `Someone`).
  final String actorName;

  /// Actor initials for the small avatar.
  final String actorInitials;

  /// Deterministic avatar tone index from the cached profile, when known.
  final int? actorAvatarColor;

  /// Primary event sentence.
  final String primaryText;

  /// Mono meta line (group name, payment suffix or quoted comment).
  final String metaText;

  /// Formatted right-hand amount, or null for rows without money.
  final String? amountText;

  /// Effect or pending subline, or null for comment/member/settings rows.
  final String? subText;

  /// Colour tone for [subText].
  final ActivitySubTone subTone;

  /// Whether the settlement is still waiting in the outbox.
  final bool pending;

  /// Related expense id for expense/comment deep links.
  final String? expenseId;

  /// Related settlement id, used to deduplicate optimistic rows.
  final String? settlementId;

  /// Deep-link destination kind.
  final ActivityRowTarget target;
}

/// One local-calendar day section of activity rows, newest date first.
@immutable
class ActivityDaySectionData {
  /// Creates a day section.
  const new({required this.date, required this.label, required this.rows});

  /// Local calendar date.
  final DateTime date;

  /// Localized heading such as `Today · 19 Dec`.
  final String label;

  /// Rows on this date, newest first.
  final List<ActivityFeedRowData> rows;
}

/// Activity feed snapshot for the selected filter scope.
@immutable
class ActivityFeedData {
  /// Creates an activity feed snapshot.
  const new({
    required this.groups,
    required this.sections,
    required this.hasAnyEvents,
    this.selectedGroupId,
  });

  /// Active groups shown as filter chips (left groups excluded).
  final List<ActivityGroupFilterData> groups;

  /// Local-calendar day sections for the selected filter.
  final List<ActivityDaySectionData> sections;

  /// Whether any rendered event exists across active groups.
  final bool hasAnyEvents;

  /// Selected group id, or null for `All`.
  final String? selectedGroupId;

  /// Whether the selected scope has no rows.
  bool get isEmpty => sections.isEmpty;

  /// Whether the fresh global Activity empty card should be shown.
  bool get isBlank => selectedGroupId == null && !hasAnyEvents;

  /// Whether the selected group filter has no rows.
  bool get isEmptyForFilter => selectedGroupId != null && sections.isEmpty;
}

/// Provides the Activity repository wired to Drift, clock and API client.
final Provider<ActivityRepository> activityRepositoryProvider =
    Provider.autoDispose<ActivityRepository>((ref) {
      ApiClient? api;
      try {
        api = ref.watch(syncApiClientProvider);
      } on Object {
        api = null;
      }
      return ActivityRepository(
        db: ref.watch(appDatabaseProvider),
        userId: ref.watch(syncUserIdProvider),
        clock: ref.watch(syncClockProvider),
        api: api,
      );
    });

/// Watches the Activity feed for all active groups or one selected group.
final StreamProviderFamily<ActivityFeedData, String?> activityFeedProvider =
    StreamProvider.autoDispose.family<ActivityFeedData, String?>((
      ref,
      groupId,
    ) async* {
      final repository = ref.watch(activityRepositoryProvider);
      final catalog = await ref.watch(currencyCatalogProvider.future);
      if (!ref.mounted) {
        return;
      }
      yield* repository.watchFeed(catalog, groupId: groupId);
    });

/// Scope key used by [activityPagerProvider]; empty means all groups.
String activityScopeKey(String? groupId) => groupId ?? '';

/// Provides and disposes the shared [ActivityPager] for a feed filter scope.
final ProviderFamily<ActivityPager, String> activityPagerProvider = Provider
    .autoDispose
    .family<ActivityPager, String>((ref, scopeKey) {
      final repository = ref.watch(activityRepositoryProvider);
      final groupId = scopeKey.isEmpty ? null : scopeKey;
      final pager = repository.createPager(groupId: groupId);
      ref.onDispose(pager.dispose);
      return pager;
    });

/// Local read-through repository for the global Activity feed.
///
/// Local watchers read Drift activities, groups, memberships, profiles,
/// expenses, payers, splits, settlements and the outbox. Older history pages
/// are fetched through `GET /v1/activity` using the shared [ActivityPager] and
/// upserted into Drift so paging never duplicates rows.
class ActivityRepository {
  /// Creates an activity repository over [db], [userId], [clock] and [api].
  new({
    required this.db,
    required this.userId,
    required this.clock,
    required this.api,
  });

  /// Local Drift database.
  final AppDatabase db;

  /// Signed-in viewer user id.
  final String userId;

  /// Clock used for local-calendar day grouping.
  final TeiloClock clock;

  /// API client used for older activity pages, or null when unattached.
  final ApiClient? api;

  /// Watches the feed for all active groups or one active [groupId].
  Stream<ActivityFeedData> watchFeed(
    CurrencyCatalog catalog, {
    String? groupId,
  }) {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final groupsStream = db.groupsDao.watchActiveGroups();
    final membersStream = db.select(db.groupMembers).watch();
    final profilesStream = db.profilesDao.watchProfiles();
    final activitiesStream = db.select(db.activities).watch();
    final outboxStream = db.outboxDao.watchAll();
    final expensesStream = db.select(db.expenses).watch();
    final payersStream = db.select(db.expensePayers).watch();
    final splitsStream = db.select(db.expenseSplits).watch();
    final settlementsStream = db.select(db.settlements).watch();

    return _combineLatest<ActivityFeedData>(
      <Stream<Object?>>[
        groupsStream,
        membersStream,
        profilesStream,
        activitiesStream,
        outboxStream,
        expensesStream,
        payersStream,
        splitsStream,
        settlementsStream,
      ],
      (values) => _buildFeed(
        catalog: catalog,
        l10n: l10n,
        groupId: groupId,
        groups: values[0]! as List<Group>,
        memberships: values[1]! as List<GroupMember>,
        profiles: values[2]! as List<Profile>,
        activities: values[3]! as List<Activity>,
        outbox: values[4]! as List<OutboxData>,
        expenses: values[5]! as List<Expense>,
        payers: values[6]! as List<ExpensePayer>,
        splits: values[7]! as List<ExpenseSplit>,
        settlements: values[8]! as List<Settlement>,
      ),
    );
  }

  ActivityFeedData _buildFeed({
    required CurrencyCatalog catalog,
    required AppLocalizations l10n,
    required String? groupId,
    required List<Group> groups,
    required List<GroupMember> memberships,
    required List<Profile> profiles,
    required List<Activity> activities,
    required List<OutboxData> outbox,
    required List<Expense> expenses,
    required List<ExpensePayer> payers,
    required List<ExpenseSplit> splits,
    required List<Settlement> settlements,
  }) {
    final activeMembershipGroupIds = <String>{
      for (final member in memberships)
        if (member.userId == userId && member.leftAt == null) member.groupId,
    };
    final activeGroups =
        groups
            .where(
              (group) =>
                  !group.deleted && activeMembershipGroupIds.contains(group.id),
            )
            .toList()
          ..sort((first, second) {
            final byName = first.name.toLowerCase().compareTo(
              second.name.toLowerCase(),
            );
            if (byName != 0) {
              return byName;
            }
            final byExactName = first.name.compareTo(second.name);
            if (byExactName != 0) {
              return byExactName;
            }
            return first.id.compareTo(second.id);
          });
    final groupFilters = List<ActivityGroupFilterData>.unmodifiable(
      <ActivityGroupFilterData>[
        for (final group in activeGroups)
          ActivityGroupFilterData(id: group.id, name: group.name),
      ],
    );
    final groupById = <String, Group>{
      for (final group in activeGroups) group.id: group,
    };
    final profilesById = <String, Profile>{
      for (final profile in profiles)
        if (!profile.deleted) profile.id: profile,
    };
    final expensesById = <String, Expense>{
      for (final expense in expenses) expense.id: expense,
    };
    final payersByExpense = <String, Map<String, int>>{};
    for (final payer in payers) {
      payersByExpense.putIfAbsent(
        payer.expenseId,
        () => <String, int>{},
      )[payer.userId] = payer.amountMinor;
    }
    final splitsByExpense = <String, Map<String, int>>{};
    for (final split in splits) {
      splitsByExpense.putIfAbsent(
        split.expenseId,
        () => <String, int>{},
      )[split.userId] = split.amountMinor;
    }
    final pendingSettlementIds = <String>{
      for (final row in outbox)
        if (row.entityType == 'settlement') row.entityId,
    };
    final settledActivityIds = <String>{
      for (final activity in activities)
        if (activity.type == 'settlement_recorded' &&
            activity.settlementId != null)
          activity.settlementId!,
    };

    final allRows = <ActivityFeedRowData>[];
    for (final activity in activities) {
      final group = groupById[activity.groupId];
      if (group == null) {
        continue;
      }
      final row = _buildActivityRow(
        activity: activity,
        group: group,
        catalog: catalog,
        l10n: l10n,
        profilesById: profilesById,
        expensesById: expensesById,
        payersByExpense: payersByExpense,
        splitsByExpense: splitsByExpense,
        pendingSettlementIds: pendingSettlementIds,
      );
      if (row != null) {
        allRows.add(row);
      }
    }

    for (final settlement in settlements) {
      if (settlement.deleted ||
          !pendingSettlementIds.contains(settlement.id) ||
          settledActivityIds.contains(settlement.id)) {
        continue;
      }
      final group = groupById[settlement.groupId];
      if (group == null) {
        continue;
      }
      allRows.add(
        _buildSettlementRow(
          id: 'pending-settlement-${settlement.id}',
          group: group,
          catalog: catalog,
          l10n: l10n,
          profilesById: profilesById,
          actorId: settlement.createdBy,
          settlementId: settlement.id,
          payload: <String, dynamic>{
            'from_user_id': settlement.fromUserId,
            'to_user_id': settlement.toUserId,
            'amount_minor': settlement.amountMinor,
            'currency': settlement.currency,
          },
          createdAt: settlement.updatedAt.toUtc(),
          pending: true,
        ),
      );
    }

    allRows.sort((first, second) {
      final byCreated = second.createdAt.compareTo(first.createdAt);
      if (byCreated != 0) {
        return byCreated;
      }
      return second.id.compareTo(first.id);
    });

    final filteredRows = groupId == null
        ? allRows
        : allRows.where((row) => row.groupId == groupId).toList();
    return ActivityFeedData(
      groups: groupFilters,
      sections: _groupRowsByLocalDay(filteredRows, l10n),
      hasAnyEvents: allRows.isNotEmpty,
      selectedGroupId: groupId,
    );
  }

  ActivityFeedRowData? _buildActivityRow({
    required Activity activity,
    required Group group,
    required CurrencyCatalog catalog,
    required AppLocalizations l10n,
    required Map<String, Profile> profilesById,
    required Map<String, Expense> expensesById,
    required Map<String, Map<String, int>> payersByExpense,
    required Map<String, Map<String, int>> splitsByExpense,
    required Set<String> pendingSettlementIds,
  }) {
    final type = activity.type;
    if (type == 'group_created') {
      return null;
    }
    final payload = _decodePayload(activity.payload);
    final currency = _resolveCurrency(catalog, group.currency);
    final actorInfo = _actorInfo(
      activity.actorId,
      profilesById: profilesById,
      l10n: l10n,
    );

    switch (type) {
      case 'expense_added':
      case 'expense_updated':
      case 'expense_deleted':
        final description =
            _stringField(payload, 'description') ?? l10n.activityUnknownExpense;
        final primary = switch (type) {
          'expense_added' => l10n.activityExpenseAdded(
            actorInfo.name,
            description,
          ),
          'expense_updated' => l10n.activityExpenseUpdated(
            actorInfo.name,
            description,
          ),
          _ => l10n.activityExpenseDeleted(actorInfo.name, description),
        };
        final expenseId =
            activity.expenseId ?? _stringField(payload, 'expense_id');
        final amountMinor = _intField(payload, 'amount_minor') ?? 0;
        final effect = _expenseEffect(
          expenseId: expenseId,
          currency: currency,
          l10n: l10n,
          payersByExpense: payersByExpense,
          splitsByExpense: splitsByExpense,
        );
        return ActivityFeedRowData(
          id: activity.id,
          groupId: group.id,
          type: type,
          createdAt: activity.createdAt.toUtc(),
          groupName: group.name,
          actorId: activity.actorId,
          actorName: actorInfo.name,
          actorInitials: actorInfo.initials,
          actorAvatarColor: actorInfo.avatarColor,
          primaryText: primary,
          metaText: group.name,
          amountText: _formatMoney(currency, amountMinor),
          subText: effect.text,
          subTone: effect.tone,
          expenseId: expenseId,
          target: expenseId != null
              ? ActivityRowTarget.expense
              : ActivityRowTarget.group,
        );
      case 'settlement_recorded':
        final settlementId =
            activity.settlementId ?? _stringField(payload, 'settlement_id');
        final pending =
            settlementId != null && pendingSettlementIds.contains(settlementId);
        return _buildSettlementRow(
          id: activity.id,
          group: group,
          catalog: catalog,
          l10n: l10n,
          profilesById: profilesById,
          actorId: activity.actorId,
          settlementId: settlementId,
          payload: payload,
          createdAt: activity.createdAt.toUtc(),
          pending: pending,
        );
      case 'comment_added':
        final expenseId =
            activity.expenseId ?? _stringField(payload, 'expense_id');
        final description =
            _expenseDescription(expenseId, expensesById) ??
            l10n.activityUnknownExpense;
        final body = _stringField(payload, 'body');
        final meta = body == null || body.isEmpty
            ? group.name
            : l10n.activityCommentMeta(group.name, body);
        return ActivityFeedRowData(
          id: activity.id,
          groupId: group.id,
          type: type,
          createdAt: activity.createdAt.toUtc(),
          groupName: group.name,
          actorId: activity.actorId,
          actorName: actorInfo.name,
          actorInitials: actorInfo.initials,
          actorAvatarColor: actorInfo.avatarColor,
          primaryText: l10n.activityCommentAdded(actorInfo.name, description),
          metaText: meta,
          expenseId: expenseId,
          target: expenseId != null
              ? ActivityRowTarget.expense
              : ActivityRowTarget.group,
        );
      case 'member_joined':
      case 'member_left':
        final personId = _stringField(payload, 'user_id') ?? activity.actorId;
        final personName = _displayName(
          personId,
          profilesById: profilesById,
          l10n: l10n,
        );
        final primary = type == 'member_joined'
            ? l10n.activityMemberJoined(personName, group.name)
            : l10n.activityMemberLeft(personName, group.name);
        return ActivityFeedRowData(
          id: activity.id,
          groupId: group.id,
          type: type,
          createdAt: activity.createdAt.toUtc(),
          groupName: group.name,
          actorId: activity.actorId,
          actorName: actorInfo.name,
          actorInitials: actorInfo.initials,
          actorAvatarColor: actorInfo.avatarColor,
          primaryText: primary,
          metaText: group.name,
          target: ActivityRowTarget.group,
        );
      case 'group_settings_changed':
        final changed = payload['changed'];
        final changedFields = changed is List
            ? changed.map((value) => '$value').toSet()
            : const <String>{};
        final currencyValue = _stringField(payload, 'currency');
        final currencyChanged =
            changedFields.contains('currency') &&
            currencyValue != null &&
            currencyValue.isNotEmpty;
        final simplifyChanged = changedFields.contains('simplify_debts');
        if (!currencyChanged && !simplifyChanged) {
          return null;
        }
        final String primary;
        if (currencyChanged) {
          primary = l10n.activitySettingsCurrency(
            actorInfo.name,
            currencyValue,
          );
        } else if (payload['simplify_debts'] == true) {
          primary = l10n.activitySettingsSimplifyOn(actorInfo.name);
        } else {
          primary = l10n.activitySettingsSimplifyOff(actorInfo.name);
        }
        return ActivityFeedRowData(
          id: activity.id,
          groupId: group.id,
          type: type,
          createdAt: activity.createdAt.toUtc(),
          groupName: group.name,
          actorId: activity.actorId,
          actorName: actorInfo.name,
          actorInitials: actorInfo.initials,
          actorAvatarColor: actorInfo.avatarColor,
          primaryText: primary,
          metaText: group.name,
          target: ActivityRowTarget.group,
        );
      default:
        return null;
    }
  }

  ActivityFeedRowData _buildSettlementRow({
    required String id,
    required Group group,
    required CurrencyCatalog catalog,
    required AppLocalizations l10n,
    required Map<String, Profile> profilesById,
    required String actorId,
    required String? settlementId,
    required Map<String, dynamic> payload,
    required DateTime createdAt,
    required bool pending,
  }) {
    final currency = _resolveCurrency(catalog, group.currency);
    final actorInfo = _actorInfo(
      actorId,
      profilesById: profilesById,
      l10n: l10n,
    );
    final fromUserId = _stringField(payload, 'from_user_id') ?? '';
    final toUserId = _stringField(payload, 'to_user_id') ?? '';
    final fromName = _displayName(
      fromUserId,
      profilesById: profilesById,
      l10n: l10n,
    );
    final toName = _displayName(
      toUserId,
      profilesById: profilesById,
      l10n: l10n,
      lower: true,
    );
    final amountMinor = _intField(payload, 'amount_minor') ?? 0;
    final String subText;
    final ActivitySubTone subTone;
    if (pending) {
      subText = l10n.syncSyncing;
      subTone = ActivitySubTone.pending;
    } else if (fromUserId == userId) {
      subText = _formatSignedMoney(currency, amountMinor);
      subTone = ActivitySubTone.positive;
    } else if (toUserId == userId) {
      subText = _formatSignedMoney(currency, -amountMinor);
      subTone = ActivitySubTone.negative;
    } else {
      subText = l10n.expenseEffectNotInvolved;
      subTone = ActivitySubTone.neutral;
    }
    return ActivityFeedRowData(
      id: id,
      groupId: group.id,
      type: 'settlement_recorded',
      createdAt: createdAt,
      groupName: group.name,
      actorId: actorId,
      actorName: actorInfo.name,
      actorInitials: actorInfo.initials,
      actorAvatarColor: actorInfo.avatarColor,
      primaryText: l10n.activitySettlementRecorded(fromName, toName),
      metaText: l10n.activityMetaPayment(group.name),
      amountText: _formatMoney(currency, amountMinor),
      subText: subText,
      subTone: subTone,
      pending: pending,
      settlementId: settlementId,
      target: ActivityRowTarget.payments,
    );
  }

  ({String? text, ActivitySubTone tone}) _expenseEffect({
    required String? expenseId,
    required Currency currency,
    required AppLocalizations l10n,
    required Map<String, Map<String, int>> payersByExpense,
    required Map<String, Map<String, int>> splitsByExpense,
  }) {
    if (expenseId == null) {
      return (text: null, tone: ActivitySubTone.neutral);
    }
    final payers = payersByExpense[expenseId] ?? const <String, int>{};
    final splits = splitsByExpense[expenseId] ?? const <String, int>{};
    if (payers.isEmpty && splits.isEmpty) {
      return (text: null, tone: ActivitySubTone.neutral);
    }
    final paid = payers[userId] ?? 0;
    final owed = splits[userId] ?? 0;
    final effect = paid - owed;
    if (effect > 0) {
      return (
        text: _formatSignedMoney(currency, effect),
        tone: ActivitySubTone.positive,
      );
    }
    if (effect < 0) {
      return (
        text: _formatSignedMoney(currency, effect),
        tone: ActivitySubTone.negative,
      );
    }
    if (paid == 0 && owed == 0) {
      return (
        text: l10n.expenseEffectNotInvolved,
        tone: ActivitySubTone.neutral,
      );
    }
    return (text: l10n.expenseEffectSquare, tone: ActivitySubTone.neutral);
  }

  List<ActivityDaySectionData> _groupRowsByLocalDay(
    List<ActivityFeedRowData> rows,
    AppLocalizations l10n,
  ) {
    final now = clock.now().toLocal();
    final today = DateTime(now.year, now.month, now.day);
    final yesterday = DateTime(today.year, today.month, today.day - 1);
    final buckets = <DateTime, List<ActivityFeedRowData>>{};
    for (final row in rows) {
      final local = row.createdAt.toLocal();
      final date = DateTime(local.year, local.month, local.day);
      buckets.putIfAbsent(date, () => <ActivityFeedRowData>[]).add(row);
    }
    final dates = buckets.keys.toList()..sort((a, b) => b.compareTo(a));
    return <ActivityDaySectionData>[
      for (final date in dates)
        ActivityDaySectionData(
          date: date,
          label: _dayLabel(
            date,
            today: today,
            yesterday: yesterday,
            l10n: l10n,
          ),
          rows: List<ActivityFeedRowData>.unmodifiable(buckets[date]!),
        ),
    ];
  }

  String _dayLabel(
    DateTime date, {
    required DateTime today,
    required DateTime yesterday,
    required AppLocalizations l10n,
  }) {
    final String prefix;
    if (date == today) {
      prefix = l10n.dateToday;
    } else if (date == yesterday) {
      prefix = l10n.dateYesterday;
    } else {
      prefix = DateFormat('EEEE', 'en_US').format(date);
    }
    final suffix = DateFormat('d MMM', 'en_US').format(date);
    return '$prefix · $suffix';
  }

  ({String name, String initials, int? avatarColor}) _actorInfo(
    String actorId, {
    required Map<String, Profile> profilesById,
    required AppLocalizations l10n,
  }) {
    final profile = profilesById[actorId];
    final name = _displayName(actorId, profilesById: profilesById, l10n: l10n);
    return (
      name: name,
      initials: _initialsFor(name, l10n.groupsMonogramFallback),
      avatarColor: profile?.avatarColor,
    );
  }

  String _displayName(
    String userId, {
    required Map<String, Profile> profilesById,
    required AppLocalizations l10n,
    bool lower = false,
  }) {
    if (userId == this.userId) {
      return lower ? l10n.groupsYouLowerName : l10n.groupsYouName;
    }
    final profile = profilesById[userId];
    if (profile != null && profile.displayName.isNotEmpty) {
      return profile.displayName;
    }
    return l10n.groupsUnknownMember;
  }

  String? _expenseDescription(
    String? expenseId,
    Map<String, Expense> expensesById,
  ) {
    if (expenseId == null) {
      return null;
    }
    final expense = expensesById[expenseId];
    if (expense == null || expense.description.isEmpty) {
      return null;
    }
    return expense.description;
  }

  String _initialsFor(String name, String fallback) {
    final words = <String>[];
    for (final raw in name.trim().split(RegExp(r'\s+'))) {
      final letters = raw.replaceAll(RegExp('[^A-Za-z0-9]'), '');
      if (letters.isNotEmpty) {
        words.add(letters);
      }
    }
    if (words.isEmpty) {
      return fallback;
    }
    if (words.length == 1) {
      final word = words.first;
      return (word.length >= 2 ? word.substring(0, 2) : word).toUpperCase();
    }
    return (words.first[0] + words[1][0]).toUpperCase();
  }

  Currency _resolveCurrency(CurrencyCatalog catalog, String code) {
    return catalog.lookup(code) ??
        Currency(code: code, name: code, symbol: code, exponent: 2);
  }

  String _formatMoney(Currency currency, int minorUnits) {
    return MoneyFormatter.format(
      Money(minorUnits: minorUnits.abs(), currency: currency),
      locale: 'en_US',
    );
  }

  String _formatSignedMoney(Currency currency, int minorUnits) {
    return MoneyFormatter.formatSigned(
      Money(minorUnits: minorUnits, currency: currency),
      locale: 'en_US',
    );
  }

  Map<String, dynamic> _decodePayload(String raw) {
    if (raw.trim().isEmpty) {
      return const <String, dynamic>{};
    }
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    } on FormatException {
      return const <String, dynamic>{};
    }
    return const <String, dynamic>{};
  }

  String? _stringField(Map<String, dynamic> payload, String key) {
    final value = payload[key];
    if (value is String && value.isNotEmpty) {
      return value;
    }
    return null;
  }

  int? _intField(Map<String, dynamic> payload, String key) {
    final value = payload[key];
    if (value is int) {
      return value;
    }
    if (value is num) {
      return value.toInt();
    }
    return null;
  }

  /// Fetches one older activity page for [groupId] using [before] cursor.
  Future<models.ActivityListResponse> loadOlder({
    String? groupId,
    String? before,
    int limit = 50,
  }) {
    final client = api;
    if (client == null) {
      return Future<models.ActivityListResponse>.error(const NetworkFailure());
    }
    return client.activity(groupId: groupId, before: before, limit: limit);
  }

  /// Upserts returned [items] into the local Drift activity cache atomically.
  Future<void> cacheActivities(List<models.Activity> items) async {
    if (items.isEmpty) {
      return;
    }
    await db.transaction(() async {
      for (final item in items) {
        await db.activitiesDao.upsertActivity(activityCompanionFor(item));
      }
    });
  }

  /// Returns the oldest visible cached activity id for the cursor.
  Future<String?> oldestVisibleActivityId({String? groupId}) async {
    final condition =
        db.groups.deleted.equals(false) &
        db.groupMembers.leftAt.isNull() &
        (groupId == null
            ? const Constant(true)
            : db.activities.groupId.equals(groupId));
    final query =
        db.select(db.activities).join([
            innerJoin(db.groups, db.groups.id.equalsExp(db.activities.groupId)),
            innerJoin(
              db.groupMembers,
              db.groupMembers.groupId.equalsExp(db.activities.groupId) &
                  db.groupMembers.userId.equals(userId),
            ),
          ])
          ..where(condition)
          ..orderBy([
            OrderingTerm.asc(db.activities.createdAt),
            OrderingTerm.asc(db.activities.id),
          ])
          ..limit(1);
    final row = await query.getSingleOrNull();
    return row?.readTable(db.activities).id;
  }

  /// Builds the shared pager wired to this repository's fetch/cache paths.
  ///
  /// The first older-page request anchors `before` at the oldest locally
  /// cached visible activity id, then follows the server `next_before` cursor.
  ActivityPager createPager({String? groupId, int limit = 50}) {
    return ActivityPager(
      fetchPage: (before) async {
        final client = api;
        if (client == null) {
          throw const NetworkFailure();
        }
        var cursor = before;
        cursor ??= await oldestVisibleActivityId(groupId: groupId);
        final page = await client.activity(
          groupId: groupId,
          before: cursor,
          limit: limit,
        );
        return page;
      },
      cache: cacheActivities,
    );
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
