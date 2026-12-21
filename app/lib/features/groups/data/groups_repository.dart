import 'dart:async';
import 'dart:collection';
import 'dart:ui' show Locale;

import 'package:drift/drift.dart';
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show StreamProviderFamily;
import 'package:intl/intl.dart';
import 'package:teilo/core/api/models/models.dart'
    show CreateGroupRequest, UpdateGroupRequest;
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/ledger/balance_calculator.dart'
    show ExpenseLedgerRow, SettlementRow;
import 'package:teilo/core/ledger/group_ledger.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/money/money.dart';
import 'package:teilo/core/money/money_formatter.dart';
import 'package:teilo/core/push/push_permission_gate.dart';
import 'package:teilo/core/sync/mutation_writer.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/time/clock.dart';
import 'package:teilo/features/groups/data/invites_repository.dart'
    show InviteLink;
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Loads the bundled ISO 4217 currency fixture shared by group screens.
final FutureProvider<CurrencyCatalog> currencyCatalogProvider =
    FutureProvider<CurrencyCatalog>((ref) {
      return CurrencyCatalog.fromAsset();
    });

/// Provides the clock used for local-calendar labels in group lists.
final Provider<TeiloClock> groupsClockProvider = Provider<TeiloClock>((ref) {
  return ref.watch(syncClockProvider);
});

/// Provides the groups repository wired to Drift, [MutationWriter] and sync.
final Provider<GroupsRepository> groupsRepositoryProvider =
    Provider.autoDispose<GroupsRepository>((ref) {
      final db = ref.watch(appDatabaseProvider);
      final userId = ref.watch(syncUserIdProvider);
      final writer = ref.watch(mutationWriterProvider);
      final clock = ref.watch(groupsClockProvider);
      final syncController = ref.read(syncControllerProvider.notifier);
      final permissionGate = ref.watch(pushPermissionGateProvider);
      return GroupsRepository(
        db: db,
        userId: userId,
        writer: writer,
        clock: clock,
        kick: () {
          unawaited(syncController.kick());
        },
        permissionGate: permissionGate,
      );
    });

/// Resolves the New group sheet default currency from device state.
final FutureProvider<String> newGroupDefaultCurrencyProvider =
    FutureProvider.autoDispose<String>((ref) async {
      final repository = ref.watch(groupsRepositoryProvider);
      final catalog = await ref.watch(currencyCatalogProvider.future);
      if (!ref.mounted) {
        return 'USD';
      }
      final currency = await repository.defaultCurrency(catalog);
      return currency;
    });

/// Watches the Groups home read model with per-group balances and counts.
final StreamProvider<GroupsList> groupsListProvider =
    StreamProvider.autoDispose<GroupsList>((ref) async* {
      final repository = ref.watch(groupsRepositoryProvider);
      final catalog = await ref.watch(currencyCatalogProvider.future);
      if (!ref.mounted) {
        return;
      }
      yield* repository.watchGroupsList(catalog);
    });

/// One group row on the Groups home list.
@immutable
class GroupRowData {
  /// Creates a group row read model.
  const new({
    required this.id,
    required this.name,
    required this.currencyCode,
    required this.currency,
    required this.icon,
    required this.color,
    required this.netMinor,
    required this.balanceFormatted,
    required this.hasRows,
    required this.settled,
    required this.memberCount,
    required this.latestActivityLine,
    required this.dateLabel,
    required this.metaLine,
    required this.lastActivityDate,
    required this.pending,
    required this.updatedAt,
  });

  /// Group identifier.
  final String id;

  /// Group display name.
  final String name;

  /// ISO 4217 currency code for the group.
  final String currencyCode;

  /// Resolved currency metadata used for formatting.
  final Currency currency;

  /// Curated icon key, or empty for the monogram fallback.
  final String icon;

  /// Group colour token index (0..4).
  final int color;

  /// Signed balance of the signed-in user in group minor units.
  final int netMinor;

  /// Absolute net formatted in the group currency.
  final String balanceFormatted;

  /// Whether the group has any expense or settlement rows.
  final bool hasRows;

  /// Whether the group is settled (zero net with at least one row).
  final bool settled;

  /// Number of active members.
  final int memberCount;

  /// Latest activity line from the newest expense or settlement.
  final String latestActivityLine;

  /// Local relative short date label or the `new` placeholder.
  final String dateLabel;

  /// Mono metadata line: currency · member count · date label.
  final String metaLine;

  /// Latest activity plain date (`YYYY-MM-DD`), or null when empty.
  final String? lastActivityDate;

  /// Whether any outbox row is pending for this group.
  final bool pending;

  /// Last update timestamp used for stable sorting.
  final DateTime updatedAt;

  /// Whether the group is listed under Open.
  bool get isOpen => !settled;

  /// Whether the signed-in user is owed in this group.
  bool get owedToYou => netMinor > 0;

  /// Whether the signed-in user owes in this group.
  bool get youOwe => netMinor < 0;
}

/// Groups home snapshot with open/settled lists and currency-free counts.
@immutable
class GroupsList {
  /// Creates a Groups home snapshot.
  const new({
    required this.openGroups,
    required this.settledGroups,
    required this.owedToYouCount,
    required this.youOweCount,
    required this.allSquareCount,
    required this.dateKicker,
  });

  /// Open groups sorted latest activity first.
  final List<GroupRowData> openGroups;

  /// Settled groups sorted latest activity first.
  final List<GroupRowData> settledGroups;

  /// Number of groups where the signed-in user is owed.
  final int owedToYouCount;

  /// Number of groups where the signed-in user owes.
  final int youOweCount;

  /// Number of settled groups (net zero with at least one row).
  final int allSquareCount;

  /// Local date kicker shown above the Groups title.
  final String dateKicker;

  /// Whether there are no active groups.
  bool get isEmpty => openGroups.isEmpty && settledGroups.isEmpty;
}

/// Settings and members read model for one active group.
@immutable
class GroupSettingsData {
  /// Creates a settings and members snapshot for [group].
  const new({
    required this.group,
    required this.currency,
    required this.currentUserId,
    required this.members,
    required this.profiles,
    required this.ownMembership,
    required this.ownerUserId,
    required this.ledger,
    required this.hasRowsIncludingDeleted,
    required this.paidMinorByMember,
    required this.memberIdsWithHistory,
    required this.activeInvites,
  });

  /// Underlying group row.
  final Group group;

  /// Resolved group currency metadata.
  final Currency currency;

  /// Signed-in viewer user id.
  final String currentUserId;

  /// Active members sorted viewer first, then join time and id.
  final List<GroupMember> members;

  /// Cached non-deleted profiles keyed by user id.
  final Map<String, Profile> profiles;

  /// Signed-in user's membership row, including a left row when present.
  final GroupMember? ownMembership;

  /// Active owner user id, falling back to the group creator.
  final String ownerUserId;

  /// Ledger over active members and non-deleted expenses/settlements.
  final GroupLedger ledger;

  /// Whether any expense or settlement row exists, soft-deleted included.
  final bool hasRowsIncludingDeleted;

  /// Out-of-pocket paid minor units for each active member.
  final Map<String, int> paidMinorByMember;

  /// Member ids referenced by non-deleted expenses or settlements.
  final Set<String> memberIdsWithHistory;

  /// Locally cached active invite links (local URLs plus server metadata).
  final List<InviteLink> activeInvites;

  /// Whether the signed-in user is an active member.
  bool get isActiveMember =>
      ownMembership != null && ownMembership!.leftAt == null;

  /// Whether the group is read-only because the caller left or is absent.
  bool get left => !isActiveMember;

  /// Signed-in user's active role, or `member` when unavailable.
  String get role => isActiveMember ? ownMembership!.role : 'member';

  /// Whether the signed-in user owns the group.
  bool get isOwner => isActiveMember && role == 'owner';

  /// Number of active members.
  int get activeMemberCount => members.length;
}

/// One known-person candidate for the Add member sheet.
@immutable
class AddMemberCandidate {
  /// Creates a candidate for [userId].
  const new({
    required this.userId,
    required this.profile,
    required this.sharedGroupNames,
  });

  /// Candidate user id.
  final String userId;

  /// Cached profile, when available.
  final Profile? profile;

  /// Other active groups shared with the signed-in user, sorted by name.
  final List<String> sharedGroupNames;
}

/// Candidate list for adding a known person to [groupId].
@immutable
class AddMemberCandidates {
  /// Creates an add-member candidate list.
  const new({required this.groupId, required this.candidates});

  /// Target group id.
  final String groupId;

  /// Candidates eligible to add, sorted by display name then id.
  final List<AddMemberCandidate> candidates;
}

/// Read-only watchers backing Group settings, Members & invites and Add member.
class GroupSettingsRepository {
  /// Creates a repository over the database for the signed-in user and clock.
  new({required this._db, required this._userId, required this._clock});

  final AppDatabase _db;
  final String _userId;
  final TeiloClock _clock;

  /// Watches the settings/members read model for [groupId].
  Stream<GroupSettingsData?> watchSettings(
    String groupId,
    CurrencyCatalog catalog,
  ) {
    return _combineLatest<GroupSettingsData?>(
      <Stream<Object?>>[
        _db.groupsDao.watchGroup(groupId),
        _db.groupMembersDao.watchAllMemberships(groupId),
        _db.profilesDao.watchProfiles(),
        (_db.select(
          _db.expenses,
        )..where((row) => row.groupId.equals(groupId))).watch(),
        _watchGroupPayers(groupId),
        _watchGroupSplits(groupId),
        (_db.select(
          _db.settlements,
        )..where((row) => row.groupId.equals(groupId))).watch(),
        _db.localInvitesDao.watchForGroup(groupId),
      ],
      (values) => _buildSettings(
        catalog: catalog,
        group: values[0] as Group?,
        memberships: values[1]! as List<GroupMember>,
        profiles: values[2]! as List<Profile>,
        expenses: values[3]! as List<Expense>,
        payers: values[4]! as List<ExpensePayer>,
        splits: values[5]! as List<ExpenseSplit>,
        settlements: values[6]! as List<Settlement>,
        invites: values[7]! as List<LocalInvite>,
      ),
    );
  }

  Stream<List<ExpensePayer>> _watchGroupPayers(String groupId) {
    final query =
        _db.select(_db.expensePayers).join([
          innerJoin(
            _db.expenses,
            _db.expenses.id.equalsExp(_db.expensePayers.expenseId),
          ),
        ])..where(
          _db.expenses.groupId.equals(groupId) &
              _db.expenses.deleted.equals(false),
        );
    return query.watch().map(
      (rows) => rows.map((row) => row.readTable(_db.expensePayers)).toList(),
    );
  }

  Stream<List<ExpenseSplit>> _watchGroupSplits(String groupId) {
    final query =
        _db.select(_db.expenseSplits).join([
          innerJoin(
            _db.expenses,
            _db.expenses.id.equalsExp(_db.expenseSplits.expenseId),
          ),
        ])..where(
          _db.expenses.groupId.equals(groupId) &
              _db.expenses.deleted.equals(false),
        );
    return query.watch().map(
      (rows) => rows.map((row) => row.readTable(_db.expenseSplits)).toList(),
    );
  }

  /// Watches known-person candidates sharing an active group with the caller.
  Stream<AddMemberCandidates> watchAddMemberCandidates(String groupId) {
    final candidate = _db.groupMembers.createAlias('candidate_member');
    final caller = _db.groupMembers.createAlias('caller_member');
    final targetCaller = _db.groupMembers.createAlias('target_caller_member');
    final targetCandidate = _db.groupMembers.createAlias(
      'target_candidate_member',
    );
    final query =
        _db.select(_db.groups).join([
            innerJoin(candidate, candidate.groupId.equalsExp(_db.groups.id)),
            leftOuterJoin(
              _db.profiles,
              _db.profiles.id.equalsExp(candidate.userId) &
                  _db.profiles.deleted.equals(false),
            ),
          ])
          ..where(
            _db.groups.deleted.equals(false) &
                _db.groups.id.equals(groupId).not() &
                candidate.leftAt.isNull() &
                candidate.userId.equals(_userId).not() &
                existsQuery(
                  _db.select(caller)..where(
                    (row) =>
                        row.groupId.equalsExp(_db.groups.id) &
                        row.userId.equals(_userId) &
                        row.leftAt.isNull(),
                  ),
                ) &
                existsQuery(
                  _db.select(targetCaller)..where(
                    (row) =>
                        row.groupId.equals(groupId) &
                        row.userId.equals(_userId) &
                        row.leftAt.isNull(),
                  ),
                ) &
                notExistsQuery(
                  _db.select(targetCandidate)..where(
                    (row) =>
                        row.groupId.equals(groupId) &
                        row.leftAt.isNull() &
                        row.userId.equalsExp(candidate.userId),
                  ),
                ),
          )
          ..orderBy([
            OrderingTerm.asc(_db.groups.name),
            OrderingTerm.asc(_db.groups.id),
          ]);
    return query.watch().map(
      (rows) => _buildCandidatesFromRows(groupId, rows, candidate),
    );
  }

  GroupSettingsData? _buildSettings({
    required CurrencyCatalog catalog,
    required Group? group,
    required List<GroupMember> memberships,
    required List<Profile> profiles,
    required List<Expense> expenses,
    required List<ExpensePayer> payers,
    required List<ExpenseSplit> splits,
    required List<Settlement> settlements,
    required List<LocalInvite> invites,
  }) {
    if (group == null) {
      return null;
    }
    final profilesById = <String, Profile>{
      for (final profile in profiles)
        if (!profile.deleted) profile.id: profile,
    };
    final activeMembers =
        memberships.where((member) => member.leftAt == null).toList()
          ..sort((first, second) {
            if (first.userId == _userId && second.userId != _userId) {
              return -1;
            }
            if (second.userId == _userId && first.userId != _userId) {
              return 1;
            }
            final byJoined = first.joinedAt.compareTo(second.joinedAt);
            if (byJoined != 0) {
              return byJoined;
            }
            return first.userId.compareTo(second.userId);
          });
    GroupMember? ownMembership;
    for (final membership in memberships) {
      if (membership.userId == _userId) {
        ownMembership = membership;
        break;
      }
    }
    final activeIds = activeMembers.map((member) => member.userId).toList();
    final activeIdSet = activeIds.toSet();
    final nonDeletedExpenses = expenses
        .where((expense) => !expense.deleted)
        .toList();
    final expenseIds = nonDeletedExpenses.map((expense) => expense.id).toSet();
    final nonDeletedSettlements = settlements
        .where((settlement) => !settlement.deleted)
        .toList();
    final filteredPayers = payers
        .where((payer) => expenseIds.contains(payer.expenseId))
        .toList();
    final filteredSplits = splits
        .where((split) => expenseIds.contains(split.expenseId))
        .toList();

    final payersByExpense = <String, Map<String, int>>{};
    for (final payer in filteredPayers) {
      payersByExpense.putIfAbsent(
        payer.expenseId,
        () => <String, int>{},
      )[payer.userId] = payer.amountMinor;
    }
    final splitsByExpense = <String, Map<String, int>>{};
    for (final split in filteredSplits) {
      splitsByExpense.putIfAbsent(
        split.expenseId,
        () => <String, int>{},
      )[split.userId] = split.amountMinor;
    }
    final ledger = GroupLedger(
      members: activeIds,
      expenses: <ExpenseLedgerRow>[
        for (final expense in nonDeletedExpenses)
          ExpenseLedgerRow(
            payers: payersByExpense[expense.id] ?? const <String, int>{},
            splits: splitsByExpense[expense.id] ?? const <String, int>{},
          ),
      ],
      settlements: <SettlementRow>[
        for (final settlement in nonDeletedSettlements)
          SettlementRow(
            from: settlement.fromUserId,
            to: settlement.toUserId,
            amountMinor: settlement.amountMinor,
          ),
      ],
      currentUserId: _userId,
    );

    final paidMinorByMember = <String, int>{for (final id in activeIds) id: 0};
    for (final payer in filteredPayers) {
      if (activeIdSet.contains(payer.userId)) {
        paidMinorByMember[payer.userId] =
            (paidMinorByMember[payer.userId] ?? 0) + payer.amountMinor;
      }
    }
    final memberIdsWithHistory = <String>{
      for (final payer in filteredPayers) payer.userId,
      for (final split in filteredSplits) split.userId,
      for (final settlement in nonDeletedSettlements) ...<String>[
        settlement.fromUserId,
        settlement.toUserId,
      ],
    };

    var ownerUserId = group.createdBy;
    for (final member in activeMembers) {
      if (member.role == 'owner') {
        ownerUserId = member.userId;
        break;
      }
    }

    final now = _clock.now().toUtc();
    final links = <InviteLink>[];
    for (final row in invites) {
      final expiresAt = row.expiresAt.toUtc();
      if (!row.revoked &&
          row.maxUses > 0 &&
          expiresAt.isAfter(now) &&
          row.uses < row.maxUses) {
        links.add(
          InviteLink(
            id: row.id,
            groupId: row.groupId,
            url: row.url,
            expiresAt: expiresAt,
            maxUses: row.maxUses,
            uses: row.uses,
            createdAt: row.createdAt.toUtc(),
            revoked: row.revoked,
          ),
        );
      }
    }
    links.sort((first, second) {
      final byCreated = second.createdAt.compareTo(first.createdAt);
      if (byCreated != 0) {
        return byCreated;
      }
      return second.id.compareTo(first.id);
    });
    final currency =
        catalog.lookup(group.currency) ??
        Currency(
          code: group.currency,
          name: group.currency,
          symbol: group.currency,
          exponent: 2,
        );
    return GroupSettingsData(
      group: group,
      currency: currency,
      currentUserId: _userId,
      members: List<GroupMember>.unmodifiable(activeMembers),
      profiles: Map<String, Profile>.unmodifiable(profilesById),
      ownMembership: ownMembership,
      ownerUserId: ownerUserId,
      ledger: ledger,
      hasRowsIncludingDeleted: expenses.isNotEmpty || settlements.isNotEmpty,
      paidMinorByMember: Map<String, int>.unmodifiable(paidMinorByMember),
      memberIdsWithHistory: Set<String>.unmodifiable(memberIdsWithHistory),
      activeInvites: List<InviteLink>.unmodifiable(links),
    );
  }

  AddMemberCandidates _buildCandidatesFromRows(
    String groupId,
    List<TypedResult> rows,
    $GroupMembersTable candidateTable,
  ) {
    final sharedByCandidate = <String, LinkedHashSet<String>>{};
    final profilesById = <String, Profile>{};
    for (final row in rows) {
      final group = row.readTable(_db.groups);
      final member = row.readTable(candidateTable);
      final profile = row.readTableOrNull(_db.profiles);
      sharedByCandidate
          .putIfAbsent(member.userId, LinkedHashSet<String>.new)
          .add(group.name);
      if (profile != null) {
        profilesById[member.userId] = profile;
      }
    }
    final userIds = sharedByCandidate.keys.toList()
      ..sort((first, second) {
        final firstProfile = profilesById[first];
        final secondProfile = profilesById[second];
        final firstKey =
            (firstProfile != null && firstProfile.displayName.isNotEmpty
                    ? firstProfile.displayName
                    : first)
                .toLowerCase();
        final secondKey =
            (secondProfile != null && secondProfile.displayName.isNotEmpty
                    ? secondProfile.displayName
                    : second)
                .toLowerCase();
        final byName = firstKey.compareTo(secondKey);
        if (byName != 0) {
          return byName;
        }
        return first.compareTo(second);
      });
    return AddMemberCandidates(
      groupId: groupId,
      candidates: List<AddMemberCandidate>.unmodifiable(<AddMemberCandidate>[
        for (final userId in userIds)
          AddMemberCandidate(
            userId: userId,
            profile: profilesById[userId],
            sharedGroupNames: List<String>.unmodifiable(
              sharedByCandidate[userId]!.toList(),
            ),
          ),
      ]),
    );
  }
}

/// Provides the group settings and candidate read repository.
final Provider<GroupSettingsRepository> groupSettingsRepositoryProvider =
    Provider.autoDispose<GroupSettingsRepository>((ref) {
      return GroupSettingsRepository(
        db: ref.watch(appDatabaseProvider),
        userId: ref.watch(syncUserIdProvider),
        clock: ref.watch(groupsClockProvider),
      );
    });

/// Watches settings and members data for a group id.
final StreamProviderFamily<GroupSettingsData?, String> groupSettingsProvider =
    StreamProvider.autoDispose.family<GroupSettingsData?, String>((
      ref,
      groupId,
    ) async* {
      final repository = ref.watch(groupSettingsRepositoryProvider);
      final catalog = await ref.watch(currencyCatalogProvider.future);
      if (!ref.mounted) {
        return;
      }
      yield* repository.watchSettings(groupId, catalog);
    });

/// Watches known-person candidates for the target group id.
final StreamProviderFamily<AddMemberCandidates, String>
addMemberCandidatesProvider = StreamProvider.autoDispose
    .family<AddMemberCandidates, String>((ref, groupId) {
      return ref
          .watch(groupSettingsRepositoryProvider)
          .watchAddMemberCandidates(groupId);
    });

/// Local-first repository for group lists and group mutation commands.
class GroupsRepository {
  /// Creates a repository for the signed-in user.
  new({
    required this._db,
    required this._userId,
    required this._writer,
    required this._clock,
    required this._kick,
    this._permissionGate,
  });

  final AppDatabase _db;
  final String _userId;
  final MutationWriter _writer;
  final TeiloClock _clock;
  final void Function() _kick;
  final PushPermissionGate? _permissionGate;

  /// Locally creates a group with owner membership and queues an outbox row.
  Future<void> createGroup(CreateGroupRequest request) async {
    await _writer.createGroup(request);
    await _db.localMetaDao.set(
      LocalMetaKeys.lastGroupCurrency,
      request.currency,
    );
    _kick();
    unawaited(_permissionGate?.maybeRequestAfterFirstGroup());
  }

  /// Locally updates group settings and queues an outbox update.
  Future<void> updateGroup(String groupId, UpdateGroupRequest request) async {
    await _writer.updateGroup(groupId, request);
    _kick();
  }

  /// Locally toggles a group's simplify-debts flag and queues an update.
  Future<void> setSimplify(String groupId, bool simplify) async {
    final group = await _db.groupsDao.getGroup(groupId);
    if (group == null || group.simplifyDebts == simplify) {
      return;
    }
    await updateGroup(
      groupId,
      UpdateGroupRequest(
        name: group.name,
        currency: group.currency,
        icon: group.icon,
        color: group.color,
        simplifyDebts: simplify,
        baseVersion: group.serverVersion,
      ),
    );
  }

  /// Locally deletes an empty group and queues an outbox delete.
  Future<void> deleteGroup(String groupId, int baseVersion) async {
    await _writer.deleteGroup(groupId, baseVersion);
    _kick();
  }

  /// Marks the signed-in user's membership left and queues the removal.
  Future<void> leaveGroup(String groupId) async {
    await _writer.leaveGroup(groupId);
    _kick();
  }

  /// Removes another member locally and queues their removal.
  Future<void> removeMember(String groupId, String memberId) async {
    await _writer.removeMember(groupId, memberId);
    _kick();
  }

  /// Adds a known member locally and queues the membership command.
  Future<void> addMember(String groupId, String memberId) async {
    await _writer.addMember(groupId, memberId);
    _kick();
  }

  /// Sets the caller's own mute flag locally and queues the command.
  Future<void> setMuted(String groupId, bool muted) async {
    await _writer.setMuted(groupId, muted);
    _kick();
  }

  /// Persists the last currency chosen for a new group on this device.
  Future<void> rememberCurrency(String code) {
    return _db.localMetaDao.set(LocalMetaKeys.lastGroupCurrency, code);
  }

  /// Resolves the New group default currency.
  ///
  /// Precedence: `local_meta.last_group_currency`, then the latest group's
  /// currency, then `USD`.
  Future<String> defaultCurrency(CurrencyCatalog catalog) async {
    final last = await _db.localMetaDao.get(LocalMetaKeys.lastGroupCurrency);
    if (last != null && catalog.lookup(last) != null) {
      return last;
    }
    final latest =
        await (_db.select(_db.groups)
              ..where((row) => row.deleted.equals(false))
              ..orderBy([
                (row) => OrderingTerm.desc(row.updatedAt),
                (row) => OrderingTerm.desc(row.id),
              ])
              ..limit(1))
            .getSingleOrNull();
    if (latest != null && catalog.lookup(latest.currency) != null) {
      return latest.currency;
    }
    return 'USD';
  }

  /// Watches the Groups home snapshot with open/settled lists and counts.
  Stream<GroupsList> watchGroupsList(CurrencyCatalog catalog) {
    final l10n = lookupAppLocalizations(const Locale('en'));
    final groupsStream = (_db.select(
      _db.groups,
    )..where((row) => row.deleted.equals(false))).watch();
    final membersStream = _db.select(_db.groupMembers).watch();
    final expensesStream = (_db.select(
      _db.expenses,
    )..where((row) => row.deleted.equals(false))).watch();
    final payersStream = _db.select(_db.expensePayers).watch();
    final splitsStream = _db.select(_db.expenseSplits).watch();
    final settlementsStream = (_db.select(
      _db.settlements,
    )..where((row) => row.deleted.equals(false))).watch();
    final profilesStream = _db.profilesDao.watchProfiles();
    final outboxStream = _db.outboxDao.watchAll();

    return _combineLatest<GroupsList>(
      <Stream<Object?>>[
        groupsStream,
        membersStream,
        expensesStream,
        payersStream,
        splitsStream,
        settlementsStream,
        profilesStream,
        outboxStream,
      ],
      (values) => _buildList(
        catalog: catalog,
        l10n: l10n,
        groups: values[0]! as List<Group>,
        members: values[1]! as List<GroupMember>,
        expenses: values[2]! as List<Expense>,
        payers: values[3]! as List<ExpensePayer>,
        splits: values[4]! as List<ExpenseSplit>,
        settlements: values[5]! as List<Settlement>,
        profiles: values[6]! as List<Profile>,
        outbox: values[7]! as List<OutboxData>,
      ),
    );
  }

  GroupsList _buildList({
    required CurrencyCatalog catalog,
    required AppLocalizations l10n,
    required List<Group> groups,
    required List<GroupMember> members,
    required List<Expense> expenses,
    required List<ExpensePayer> payers,
    required List<ExpenseSplit> splits,
    required List<Settlement> settlements,
    required List<Profile> profiles,
    required List<OutboxData> outbox,
  }) {
    final now = _clock.now().toLocal();
    final today = DateTime(now.year, now.month, now.day);
    final ownActiveGroupIds = <String>{
      for (final member in members)
        if (member.userId == _userId && member.leftAt == null) member.groupId,
    };
    final activeGroups = groups
        .where(
          (group) => !group.deleted && ownActiveGroupIds.contains(group.id),
        )
        .toList();

    final profilesById = <String, Profile>{
      for (final profile in profiles)
        if (!profile.deleted) profile.id: profile,
    };
    final pendingGroupIds = <String>{
      for (final row in outbox)
        if (row.groupId != null && row.groupId!.isNotEmpty)
          row.groupId!
        else if (row.entityType == 'group' && row.entityId.isNotEmpty)
          row.entityId,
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
    final expensesByGroup = <String, List<Expense>>{};
    for (final expense in expenses) {
      if (expense.deleted) {
        continue;
      }
      expensesByGroup
          .putIfAbsent(expense.groupId, () => <Expense>[])
          .add(expense);
    }
    final settlementsByGroup = <String, List<Settlement>>{};
    for (final settlement in settlements) {
      if (settlement.deleted) {
        continue;
      }
      settlementsByGroup
          .putIfAbsent(settlement.groupId, () => <Settlement>[])
          .add(settlement);
    }
    final membersByGroup = <String, List<GroupMember>>{};
    for (final member in members) {
      if (member.leftAt != null) {
        continue;
      }
      membersByGroup
          .putIfAbsent(member.groupId, () => <GroupMember>[])
          .add(member);
    }

    final rows = <GroupRowData>[];
    for (final group in activeGroups) {
      final currency =
          catalog.lookup(group.currency) ??
          Currency(
            code: group.currency,
            name: group.currency,
            symbol: group.currency,
            exponent: 2,
          );
      final activeMembers = membersByGroup[group.id] ?? const <GroupMember>[];
      final memberIds = activeMembers.map((member) => member.userId).toList()
        ..sort();
      final groupExpenses = expensesByGroup[group.id] ?? const <Expense>[];
      final groupSettlements =
          settlementsByGroup[group.id] ?? const <Settlement>[];
      final ledger = GroupLedger(
        members: memberIds,
        expenses: <ExpenseLedgerRow>[
          for (final expense in groupExpenses)
            ExpenseLedgerRow(
              payers: payersByExpense[expense.id] ?? const <String, int>{},
              splits: splitsByExpense[expense.id] ?? const <String, int>{},
            ),
        ],
        settlements: <SettlementRow>[
          for (final settlement in groupSettlements)
            SettlementRow(
              from: settlement.fromUserId,
              to: settlement.toUserId,
              amountMinor: settlement.amountMinor,
            ),
        ],
        currentUserId: _userId,
      );
      final netMinor = ledger.standWhere(_userId);
      final hasRows = groupExpenses.isNotEmpty || groupSettlements.isNotEmpty;
      final settled = netMinor == 0 && hasRows;

      final latest = _latestActivity(groupExpenses, groupSettlements);
      final String latestLine;
      final String dateLabel;
      final String? lastActivityDate;
      if (latest == null) {
        latestLine = l10n.groupsNoExpensesYet;
        dateLabel = l10n.groupsMetaNew;
        lastActivityDate = null;
      } else {
        lastActivityDate = latest.date;
        dateLabel = _dateLabel(latest.date, l10n, today);
        latestLine = _latestLine(
          latest: latest,
          currency: currency,
          amountsByExpense: payersByExpense,
          profiles: profilesById,
          l10n: l10n,
        );
      }

      final balanceFormatted = MoneyFormatter.format(
        Money(minorUnits: netMinor.abs(), currency: currency),
        locale: 'en_US',
      );
      rows.add(
        GroupRowData(
          id: group.id,
          name: group.name,
          currencyCode: group.currency,
          currency: currency,
          icon: group.icon,
          color: group.color,
          netMinor: netMinor,
          balanceFormatted: balanceFormatted,
          hasRows: hasRows,
          settled: settled,
          memberCount: memberIds.length,
          latestActivityLine: latestLine,
          dateLabel: dateLabel,
          metaLine:
              '${group.currency} · '
              '${l10n.groupsMemberCount(memberIds.length)} · $dateLabel',
          lastActivityDate: lastActivityDate,
          pending: pendingGroupIds.contains(group.id),
          updatedAt: group.updatedAt,
        ),
      );
    }

    rows.sort(_compareRows);
    final openGroups = rows.where((row) => !row.settled).toList();
    final settledGroups = rows.where((row) => row.settled).toList();
    return GroupsList(
      openGroups: List<GroupRowData>.unmodifiable(openGroups),
      settledGroups: List<GroupRowData>.unmodifiable(settledGroups),
      owedToYouCount: rows.where((row) => row.netMinor > 0).length,
      youOweCount: rows.where((row) => row.netMinor < 0).length,
      allSquareCount: settledGroups.length,
      dateKicker: DateFormat('EEE · d MMM', 'en_US').format(now),
    );
  }

  String _latestLine({
    required _LatestActivity latest,
    required Currency currency,
    required Map<String, Map<String, int>> amountsByExpense,
    required Map<String, Profile> profiles,
    required AppLocalizations l10n,
  }) {
    if (latest.expense != null) {
      final expense = latest.expense!;
      final payers = amountsByExpense[expense.id] ?? const <String, int>{};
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
        locale: 'en_US',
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
      locale: 'en_US',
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

  String _dateLabel(String raw, AppLocalizations l10n, DateTime today) {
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
    return DateFormat('d MMM', 'en_US').format(date);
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

  int _compareRows(GroupRowData a, GroupRowData b) {
    final aDate = a.lastActivityDate;
    final bDate = b.lastActivityDate;
    if (aDate == null && bDate != null) {
      return -1;
    }
    if (aDate != null && bDate == null) {
      return 1;
    }
    if (aDate != null && bDate != null) {
      final byDate = bDate.compareTo(aDate);
      if (byDate != 0) {
        return byDate;
      }
    }
    final byUpdated = b.updatedAt.compareTo(a.updatedAt);
    if (byUpdated != 0) {
      return byUpdated;
    }
    return a.id.compareTo(b.id);
  }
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
