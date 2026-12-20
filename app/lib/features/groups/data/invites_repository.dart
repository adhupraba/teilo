import 'package:drift/drift.dart' show Value;
import 'package:flutter/foundation.dart' show immutable;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:teilo/core/api/api.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/time/clock.dart';

/// Invite link metadata with an optional device-local shareable URL.
@immutable
class InviteLink {
  /// Creates an invite link read model.
  const new({
    required this.id,
    required this.groupId,
    required this.url,
    required this.expiresAt,
    required this.maxUses,
    required this.uses,
    required this.createdAt,
    required this.revoked,
  });

  /// Server invite id.
  final String id;

  /// Owning group id.
  final String groupId;

  /// Shareable URL when this device created the link, otherwise `null`.
  final String? url;

  /// Invite expiry timestamp.
  final DateTime expiresAt;

  /// Maximum number of uses allowed by the server.
  final int maxUses;

  /// Number of uses reported by the server.
  final int uses;

  /// Creation timestamp from the server.
  final DateTime createdAt;

  /// Whether the link was revoked or pruned.
  final bool revoked;

  /// Whether this device holds a copyable URL for the link.
  bool get hasLocalUrl => url != null && url!.isNotEmpty;

  /// Whether the link is active and usable at [now].
  bool isActiveAt(DateTime now) {
    return !revoked && expiresAt.isAfter(now) && uses < maxUses && maxUses > 0;
  }

  @override
  String toString() {
    return 'InviteLink(id: $id, groupId: $groupId, '
        'url: ${hasLocalUrl ? '<redacted>' : 'null'}, revoked: $revoked)';
  }
}

/// Provider for the local-first invite link repository.
final Provider<InvitesRepository> invitesRepositoryProvider =
    Provider.autoDispose<InvitesRepository>((ref) {
      return InvitesRepository(
        db: ref.watch(appDatabaseProvider),
        api: ref.watch(syncApiClientProvider),
        clock: ref.watch(syncClockProvider),
      );
    });

/// Manages online invite link commands and the device-local URL cache.
///
/// The server's active invite list is authoritative: [listActive] keeps a
/// cached URL only while its id is present and active, and marks every other
/// cached row revoked with its URL cleared so revoked or expired links are
/// never copyable. Preview and accept stay with the invite flow repository.
class InvitesRepository {
  /// Creates a repository over the database, API client and clock.
  new({required this._db, required this._api, required this._clock});

  final AppDatabase _db;
  final ApiClient _api;
  final TeiloClock _clock;

  /// Creates a server invite link and caches its URL on this device.
  Future<InviteLink> createLink(
    String groupId, {
    int expiresInDays = 7,
    int maxUses = 10,
  }) async {
    final response = await _api.createInvite(
      groupId,
      expiresInDays: expiresInDays,
      maxUses: maxUses,
      context: MutationContext(idempotencyKey: generateIdempotencyKey()),
    );
    final createdAt = _clock.now().toUtc();
    final link = InviteLink(
      id: response.id,
      groupId: groupId,
      url: response.url,
      expiresAt: response.expiresAt.toUtc(),
      maxUses: response.maxUses,
      uses: response.uses,
      createdAt: createdAt,
      revoked: false,
    );
    await _db.localInvitesDao.upsert(
      LocalInvitesCompanion.insert(
        id: link.id,
        groupId: groupId,
        url: Value(link.url),
        expiresAt: link.expiresAt,
        maxUses: link.maxUses,
        uses: link.uses,
        createdAt: link.createdAt,
        revoked: Value(link.revoked),
      ),
    );
    return link;
  }

  /// Refreshes from the authoritative server list and returns active links.
  ///
  /// Cached URLs are retained only when their id is present and active on the
  /// server. Links absent from the response, revoked, expired or exhausted are
  /// marked revoked with their URL cleared. Links created elsewhere are cached
  /// as metadata without a URL.
  Future<List<InviteLink>> listActive(String groupId) async {
    final response = await _api.listInvites(groupId);
    final now = _clock.now().toUtc();
    final cachedRows = await _db.localInvitesDao.getForGroup(groupId);
    final cachedById = <String, LocalInvite>{
      for (final row in cachedRows) row.id: row,
    };
    final activeIds = <String>{};
    final activeLinks = <InviteLink>[];

    await _db.transaction(() async {
      for (final item in response.invites) {
        final expiresAt = item.expiresAt.toUtc();
        final active =
            item.maxUses > 0 &&
            expiresAt.isAfter(now) &&
            item.uses < item.maxUses;
        final existing = cachedById[item.id];
        if (!active) {
          if (existing != null && (!existing.revoked || existing.url != null)) {
            await _db.localInvitesDao.markRevoked(item.id);
          }
          continue;
        }
        activeIds.add(item.id);
        final retainUrl =
            existing != null && !existing.revoked && existing.url != null;
        final url = retainUrl ? existing.url : null;
        final createdAt = item.createdAt.toUtc();
        await _db.localInvitesDao.upsert(
          LocalInvitesCompanion.insert(
            id: item.id,
            groupId: groupId,
            url: Value(url),
            expiresAt: expiresAt,
            maxUses: item.maxUses,
            uses: item.uses,
            createdAt: createdAt,
            revoked: const Value(false),
          ),
        );
        activeLinks.add(
          InviteLink(
            id: item.id,
            groupId: groupId,
            url: url,
            expiresAt: expiresAt,
            maxUses: item.maxUses,
            uses: item.uses,
            createdAt: createdAt,
            revoked: false,
          ),
        );
      }

      for (final row in cachedRows) {
        if (activeIds.contains(row.id)) {
          continue;
        }
        if (!row.revoked || row.url != null) {
          await _db.localInvitesDao.markRevoked(row.id);
        }
      }
    });

    activeLinks.sort((first, second) {
      final byCreated = second.createdAt.compareTo(first.createdAt);
      if (byCreated != 0) {
        return byCreated;
      }
      return second.id.compareTo(first.id);
    });
    return List<InviteLink>.unmodifiable(activeLinks);
  }

  /// Returns locally cached active links without contacting the server.
  Future<List<InviteLink>> cachedActive(String groupId) async {
    final now = _clock.now().toUtc();
    final rows = await _db.localInvitesDao.getForGroup(groupId);
    return List<InviteLink>.unmodifiable(
      rows.map(_toLink).where((link) => link.isActiveAt(now)).toList(),
    );
  }

  /// Watches locally cached active links for [groupId].
  Stream<List<InviteLink>> watchActive(String groupId) {
    return _db.localInvitesDao.watchForGroup(groupId).map((rows) {
      final now = _clock.now().toUtc();
      return List<InviteLink>.unmodifiable(
        rows.map(_toLink).where((link) => link.isActiveAt(now)).toList(),
      );
    });
  }

  /// Revokes [inviteId] on the server and clears its local cached URL.
  Future<void> revokeLink(String groupId, String inviteId) async {
    await _api.revokeInvite(
      groupId,
      inviteId,
      context: MutationContext(idempotencyKey: generateIdempotencyKey()),
    );
    await _db.localInvitesDao.markRevoked(inviteId);
  }

  InviteLink _toLink(LocalInvite row) {
    return InviteLink(
      id: row.id,
      groupId: row.groupId,
      url: row.url,
      expiresAt: row.expiresAt.toUtc(),
      maxUses: row.maxUses,
      uses: row.uses,
      createdAt: row.createdAt.toUtc(),
      revoked: row.revoked,
    );
  }
}
