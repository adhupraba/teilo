import 'package:flutter/widgets.dart' show Locale;
import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/core/sync/conflict.dart';
import 'package:teilo/features/common/presentation/notice_copy.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

void main() {
  final l10n = lookupAppLocalizations(const Locale('en'));

  group('problemNoticeCopy', () {
    test('maps every ui-spec §5.35 problem code', () {
      expect(
        problemNoticeCopyForEvent(
          l10n,
          const ValidationRejectedNotice(
            entityType: 'group',
            groupId: 'g1',
            entityId: 'g1',
            problemCode: 'group_currency_locked',
          ),
        ),
        "Currency can't change because expenses or payments exist.",
      );
      expect(
        problemNoticeCopyForEvent(
          l10n,
          const ConflictNotice(
            entityType: 'group',
            groupId: 'g1',
            entityId: 'g1',
            problemCode: 'group_not_empty',
          ),
        ),
        "This group still has expenses or payments. It can't be deleted.",
      );
      expect(
        problemNoticeCopyForEvent(
          l10n,
          const ConflictNotice(
            entityType: 'group_member',
            groupId: 'g1',
            entityId: 'u2',
            problemCode: 'balance_not_zero',
          ),
        ),
        'Settle this balance in this group first.',
      );
      expect(
        problemNoticeCopyForEvent(
          l10n,
          const ConflictNotice(
            entityType: 'group_member',
            groupId: 'g1',
            entityId: 'u2',
            problemCode: 'member_limit_reached',
          ),
        ),
        'This group has reached its member limit.',
      );
    });

    test('returns null for generic and unrelated events', () {
      expect(problemNoticeCopy(l10n, 'validation_error'), isNull);
      expect(problemNoticeCopy(l10n, 'conflict_version'), isNull);
      expect(problemNoticeCopy(l10n, null), isNull);
      expect(
        problemNoticeCopyForEvent(
          l10n,
          const ConflictNotice(entityType: 'expense'),
        ),
        isNull,
      );
      expect(
        noticeProblemCode(const ForbiddenNotice(entityType: 'expense')),
        isNull,
      );
    });
  });

  test('formats unavailable notification target fallback notice', () {
    expect(
      noticeCopyForEvent(l10n, const NotificationTargetUnavailableNotice()),
      'This item is no longer available.',
    );
  });

  group('groupLifecycleNoticeCopy', () {
    test('localizes left and deleted confirmations', () {
      expect(
        groupLifecycleNoticeCopy(
          l10n,
          const GroupLeftNotice(groupId: 'g1', groupName: 'Lisbon Weekend'),
        ),
        'You left Lisbon Weekend.',
      );
      expect(
        groupLifecycleNoticeCopy(
          l10n,
          const GroupDeletedNotice(groupId: 'g1', groupName: 'Porto Spring'),
        ),
        'Deleted Porto Spring.',
      );
      expect(
        groupLifecycleNoticeCopy(l10n, const RefreshFromServerNotice()),
        isNull,
      );
    });
  });
}
