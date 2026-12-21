import 'package:flutter_test/flutter_test.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/features/groups/presentation/groups_screen.dart';
import 'package:teilo/features/invites/presentation/invite_expired_screen.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

import '../../app/router_test_helpers.dart';
import '../../support/golden.dart';
import '../../support/pump.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  AppLocalizations l10nOf(WidgetTester tester) {
    return AppLocalizations.of(
      tester.element(find.byType(InviteExpiredScreen)),
    )!;
  }

  group('InviteExpiredScreen expired variant', () {
    testWidgets('renders generic copy, warning tile and Back to Groups', (
      tester,
    ) async {
      await pumpTeilo(tester, const InviteExpiredScreen());
      final l10n = l10nOf(tester);

      expect(find.byKey(const Key('invite-expired-screen')), findsOneWidget);
      expect(find.byKey(const Key('auth-icon-tile')), findsOneWidget);
      expect(find.byIcon(LucideIcons.circleAlert), findsOneWidget);
      expect(find.text(l10n.inviteExpiredTitle), findsOneWidget);
      expect(find.text('This invite has expired'), findsOneWidget);
      expect(
        find.text(
          'The link is expired, revoked or has reached its maximum number of '
          'uses. Ask a group member for a new link.',
        ),
        findsOneWidget,
      );
      expect(find.byKey(const Key('invite-back-groups')), findsOneWidget);
      expect(find.text(l10n.inviteBackToGroups.toUpperCase()), findsOneWidget);
      expect(find.text(l10n.inviteExpiredNote), findsOneWidget);
      expect(find.textContaining('Ask Bob'), findsNothing);
      expect(find.byKey(const Key('invite-error-retry')), findsNothing);
      expect(tester.takeException(), isNull);
    });

    testWidgets('Back to Groups returns to the Groups tab when signed in', (
      tester,
    ) async {
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
      );
      harness.router.go('/join-error');
      await tester.pumpAndSettle();

      expect(harness.path, TeiloRoutes.joinError);
      expect(find.byType(InviteExpiredScreen), findsOneWidget);
      expect(find.text('This invite has expired'), findsOneWidget);

      await tester.tap(find.byKey(const Key('invite-back-groups')));
      await tester.pumpAndSettle();

      expect(harness.path, TeiloRoutes.groups);
      expect(find.byType(GroupsScreen), findsOneWidget);
    });

    testWidgets('signed-out /join-error stays public and generic', (
      tester,
    ) async {
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedOut(),
        bootState: const BootState.readySignedOut(),
      );
      harness.router.go('/join-error');
      await tester.pumpAndSettle();

      expect(harness.path, TeiloRoutes.joinError);
      expect(find.byType(InviteExpiredScreen), findsOneWidget);
      expect(find.text('This invite has expired'), findsOneWidget);
      expect(find.textContaining('Porto Spring'), findsNothing);
      expect(find.textContaining('Bob'), findsNothing);
    });

    testWidgets('supports 200% text scale without overflow', (tester) async {
      await pumpTeilo(
        tester,
        const InviteExpiredScreen(),
        textScale: 2,
        reducedMotion: true,
      );

      expect(find.text('This invite has expired'), findsOneWidget);
      expect(find.byKey(const Key('invite-back-groups')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });

    testWidgets('reduced motion renders without entrance fades', (
      tester,
    ) async {
      await pumpTeilo(tester, const InviteExpiredScreen(), reducedMotion: true);

      expect(
        find.descendant(
          of: find.byType(InviteExpiredScreen),
          matching: find.byType(FadeTransition),
        ),
        findsNothing,
      );
      expect(find.text('This invite has expired'), findsOneWidget);
    });
  });

  group('InviteExpiredScreen invalid variant', () {
    testWidgets('shows invalid heading, copy, Retry and Back to Groups', (
      tester,
    ) async {
      var retries = 0;
      await pumpTeilo(
        tester,
        InviteExpiredScreen(
          kind: InviteErrorKind.invalid,
          onRetry: () => retries++,
        ),
      );
      final l10n = l10nOf(tester);

      expect(find.byKey(const Key('invite-invalid-screen')), findsOneWidget);
      expect(find.text(l10n.inviteInvalidTitle), findsOneWidget);
      expect(find.text("This invite link doesn't work"), findsOneWidget);
      expect(find.text(l10n.inviteInvalidBody), findsOneWidget);
      expect(find.byKey(const Key('invite-error-retry')), findsOneWidget);
      expect(
        find.byKey(const Key('invite-back-groups-secondary')),
        findsOneWidget,
      );
      expect(find.text(l10n.inviteExpiredNote), findsOneWidget);

      await tester.tap(find.byKey(const Key('invite-error-retry')));
      await tester.pump();
      expect(retries, 1);
      expect(tester.takeException(), isNull);
    });

    testWidgets('route reason=invalid renders invalid variant generically', (
      tester,
    ) async {
      final harness = await pumpTeiloRouter(
        tester,
        authState: const AuthState.signedIn('user-1'),
        bootState: const BootState.readyAuthenticated(testAuthUser),
      );
      harness.router.go('/join-error?reason=invalid');
      await tester.pumpAndSettle();

      expect(find.byType(InviteExpiredScreen), findsOneWidget);
      expect(find.text("This invite link doesn't work"), findsOneWidget);
      expect(find.byKey(const Key('invite-error-retry')), findsNothing);
      expect(find.byKey(const Key('invite-back-groups')), findsOneWidget);

      await tester.tap(find.byKey(const Key('invite-back-groups')));
      await tester.pumpAndSettle();
      expect(harness.path, TeiloRoutes.groups);
    });

    testWidgets('supports 200% text scale without overflow', (tester) async {
      await pumpTeilo(
        tester,
        InviteExpiredScreen(kind: InviteErrorKind.invalid, onRetry: () {}),
        textScale: 2,
        reducedMotion: true,
      );

      expect(find.text("This invite link doesn't work"), findsOneWidget);
      expect(find.byKey(const Key('invite-error-retry')), findsOneWidget);
      expect(tester.takeException(), isNull);
    });
  });

  group('Invite error goldens', () {
    goldenTest(
      'invite_expired',
      (context) => const InviteExpiredScreen(),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      reducedMotion: true,
      phases: const <double>[0],
    );

    goldenTest(
      'invite_invalid',
      (context) =>
          InviteExpiredScreen(kind: InviteErrorKind.invalid, onRetry: () {}),
      platforms: const <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ],
      reducedMotion: true,
      phases: const <double>[0],
    );
  });
}
