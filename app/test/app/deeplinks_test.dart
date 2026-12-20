import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/app/deeplinks.dart';

void main() {
  group('parseAppLink', () {
    test('home links map to the root target', () {
      expect(parseAppLink(Uri.parse('teilo://')), const HomeAppLinkTarget());
      expect(parseAppLink(Uri.parse('teilo:///')), const HomeAppLinkTarget());
      expect(
        parseAppLink(Uri.parse('https://teilo.app/')),
        const HomeAppLinkTarget(),
      );
      expect(const HomeAppLinkTarget().location, '/');
    });

    test('invite and join links preserve their tokens', () {
      final invite = parseAppLink(Uri.parse('teilo://invite/tok_abc'));
      expect(invite, const InviteAppLinkTarget('tok_abc'));
      expect(invite, isA<InviteAppLinkTarget>());
      expect(invite.location, '/invite/tok_abc');

      expect(
        parseAppLink(Uri.parse('https://teilo.app/invite/tok_abc')),
        const InviteAppLinkTarget('tok_abc'),
      );
      expect(
        parseAppLink(Uri.parse('https://api.teilo.app/join/tok_xyz')),
        const JoinAppLinkTarget('tok_xyz'),
      );
      expect(
        parseAppLink(Uri.parse('teilo://join/tok_xyz')).location,
        '/join/tok_xyz',
      );
      expect(
        parseAppLink(Uri.parse('teilo://invite/tok%20space')),
        const InviteAppLinkTarget('tok space'),
      );
      expect(
        parseAppLink(Uri.parse('teilo://invite/tok%20space')).location,
        '/invite/tok%20space',
      );
    });

    test('auth callback and reset password links preserve query', () {
      final callback = parseAppLink(
        Uri.parse(
          'https://teilo.app/auth/callback?code=code-123&next=%2Fgroups',
        ),
      );
      expect(callback, isA<AuthCallbackAppLinkTarget>());
      expect(callback.location, '/auth/callback?code=code-123&next=%2Fgroups');

      final reset = parseAppLink(
        Uri.parse('teilo://reset-password?code=reset-456'),
      );
      expect(reset, isA<ResetPasswordAppLinkTarget>());
      expect(reset.location, '/reset-password?code=reset-456');

      expect(
        parseAppLink(Uri.parse('https://teilo.app/reset-password')).location,
        '/reset-password',
      );
    });

    test('group detail links preserve group id and valid tab query', () {
      final plain = parseAppLink(Uri.parse('https://teilo.app/groups/g1'));
      expect(plain, const GroupDetailAppLinkTarget('g1'));
      expect(plain.location, '/groups/g1');

      final balances = parseAppLink(
        Uri.parse('teilo://groups/g1?tab=balances'),
      );
      expect(
        balances,
        const GroupDetailAppLinkTarget('g1', tab: GroupLinkTab.balances),
      );
      expect(balances.location, '/groups/g1?tab=balances');

      final payments = parseAppLink(
        Uri.parse('https://teilo.app/groups/g1?tab=payments'),
      );
      expect(
        payments,
        const GroupDetailAppLinkTarget('g1', tab: GroupLinkTab.payments),
      );
      expect(payments.location, '/groups/g1?tab=payments');

      final invalidTab = parseAppLink(
        Uri.parse('https://teilo.app/groups/g1?tab=unknown'),
      );
      expect(invalidTab, const GroupDetailAppLinkTarget('g1'));
      expect(invalidTab.location, '/groups/g1');
    });

    test('group payments links preserve group id and tab query', () {
      final plain = parseAppLink(
        Uri.parse('https://teilo.app/groups/g1/payments'),
      );
      expect(plain, const GroupPaymentsAppLinkTarget('g1'));
      expect(plain.location, '/groups/g1/payments');

      final tabbed = parseAppLink(
        Uri.parse('teilo://groups/g1/payments?tab=payments'),
      );
      expect(
        tabbed,
        const GroupPaymentsAppLinkTarget('g1', tab: GroupLinkTab.payments),
      );
      expect(tabbed.location, '/groups/g1/payments?tab=payments');

      final balances = parseAppLink(
        Uri.parse('https://teilo.app/groups/g1/payments?tab=balances'),
      );
      expect(
        balances,
        const GroupPaymentsAppLinkTarget('g1', tab: GroupLinkTab.balances),
      );
      expect(balances.location, '/groups/g1/payments?tab=balances');
    });

    test('expense, settings and friend links map to typed targets', () {
      final expense = parseAppLink(
        Uri.parse('https://teilo.app/groups/g1/expenses/e1'),
      );
      expect(expense, const ExpenseDetailAppLinkTarget('g1', 'e1'));
      expect(expense.location, '/groups/g1/expenses/e1');

      final settings = parseAppLink(Uri.parse('teilo://groups/g1/settings'));
      expect(settings, const GroupSettingsAppLinkTarget('g1'));
      expect(settings.location, '/groups/g1/settings');

      final stats = parseAppLink(Uri.parse('teilo://groups/g1/stats'));
      expect(stats, const GroupStatsAppLinkTarget('g1'));
      expect(stats.location, '/groups/g1/stats');

      final friend = parseAppLink(Uri.parse('https://teilo.app/friends/u1'));
      expect(friend, const FriendDetailAppLinkTarget('u1'));
      expect(friend.location, '/friends/u1');
    });

    test('unsupported schemes, unknown paths and missing ids fall back', () {
      final unknown = parseAppLink(Uri.parse('mailto:alice@example.com'));
      expect(unknown, isA<UnknownAppLinkTarget>());
      expect(unknown.location, '/');
      expect(unknown.isUnknown, isTrue);
      expect(
        unknown,
        UnknownAppLinkTarget(Uri.parse('mailto:alice@example.com')),
      );

      final unknownPath = parseAppLink(
        Uri.parse('https://teilo.app/not/a/route'),
      );
      expect(unknownPath, isA<UnknownAppLinkTarget>());
      expect(unknownPath.location, '/');

      expect(
        parseAppLink(Uri.parse('https://teilo.app/invite')),
        isA<UnknownAppLinkTarget>(),
      );
      expect(
        parseAppLink(Uri.parse('https://teilo.app/join/')),
        isA<UnknownAppLinkTarget>(),
      );
      expect(
        parseAppLink(Uri.parse('https://teilo.app/groups/g1/expenses')),
        isA<UnknownAppLinkTarget>(),
      );
      expect(
        parseAppLink(Uri.parse('https://teilo.app/friends/u1/extra')),
        isA<UnknownAppLinkTarget>(),
      );
    });
  });

  group('deepLinkForNotification', () {
    test('settlement taps open the payments tab', () {
      expect(
        deepLinkForNotification(const {
          'type': 'settlement_recorded',
          'group_id': 'g1',
          'settlement_id': 's1',
        }),
        '/groups/g1/payments',
      );
      expect(
        deepLinkForNotification(const {
          'type': 'settlement_recorded',
          'group_id': 'group-2',
          'expense_id': 'e9',
          'settlement_id': 's2',
        }),
        '/groups/group-2/payments',
      );
    });

    test('expense taps open expense detail', () {
      for (final type in <String>[
        'expense_added',
        'expense_updated',
        'expense_deleted',
      ]) {
        expect(
          deepLinkForNotification({
            'type': type,
            'group_id': 'g1',
            'expense_id': 'e1',
          }),
          '/groups/g1/expenses/e1',
        );
      }
      expect(
        deepLinkForNotification(const {
          'type': 'comment_added',
          'group_id': 'g1',
          'expense_id': 'e1',
        }),
        '/groups/g1/expenses/e1',
      );
    });

    test('group-level taps open group detail', () {
      expect(
        deepLinkForNotification(const {
          'type': 'comment_added',
          'group_id': 'g1',
        }),
        '/groups/g1',
      );
      expect(
        deepLinkForNotification(const {
          'type': 'member_joined',
          'group_id': 'g1',
        }),
        '/groups/g1',
      );
      expect(
        deepLinkForNotification(const {
          'type': 'expense_added',
          'group_id': 'g1',
        }),
        '/groups/g1',
      );
      expect(
        deepLinkForNotification(const {'type': 'expense_updated'}),
        '/groups',
      );
    });

    test('unknown types and missing ids fall back to Groups', () {
      expect(
        deepLinkForNotification(const {
          'type': 'unknown_type',
          'group_id': 'g1',
          'expense_id': 'e1',
        }),
        '/groups',
      );
      expect(deepLinkForNotification(const {}), '/groups');
      expect(
        deepLinkForNotification(const {
          'type': 'settlement_recorded',
          'group_id': '',
        }),
        '/groups',
      );
    });

    test('ids are safely encoded in link paths', () {
      expect(
        deepLinkForNotification(const {
          'type': 'expense_added',
          'group_id': 'g 1',
          'expense_id': 'e/2',
        }),
        '/groups/g%201/expenses/e%2F2',
      );
    });
  });
}
