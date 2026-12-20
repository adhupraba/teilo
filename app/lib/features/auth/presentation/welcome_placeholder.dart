import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/placeholder_scaffold.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Signed-out welcome route placeholder replaced by the real screen later.
class WelcomePlaceholderScreen extends ConsumerWidget {
  /// Creates the welcome placeholder screen.
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final boot = ref.watch(bootControllerProvider);
    final redirect = GoRouterState.of(context).uri.queryParameters['redirect'];
    final signInLocation = _withRedirect('/sign-in', redirect);
    final signUpLocation = _withRedirect('/sign-up', redirect);
    final serverLocation = _withRedirect('/server', redirect);

    return PlaceholderScaffold(
      key: const Key('welcome-placeholder'),
      title: l10n.appTitle,
      subtitle: l10n.welcomeTagline,
      details: <Widget>[
        if (boot is BootServerUnreachable)
          Padding(
            padding: const EdgeInsets.only(bottom: TeiloSpacing.x6),
            child: TeiloTile(
              key: const Key('server-unreachable'),
              padding: const EdgeInsets.all(TeiloSpacing.x8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    l10n.serverUnreachable,
                    style: TeiloTypography.bodyTileTitle.copyWith(
                      color: TeiloColors.rose,
                    ),
                  ),
                  const SizedBox(height: TeiloSpacing.x2),
                  Text(
                    l10n.serverUnreachableBody,
                    style: TeiloTypography.emptyBody,
                  ),
                ],
              ),
            ),
          ),
      ],
      actions: <Widget>[
        TeiloCta(
          l10n.signIn,
          key: const Key('welcome-sign-in'),
          onTap: () => context.go(signInLocation),
        ),
        TeiloKey(
          l10n.createAccount,
          key: const Key('welcome-sign-up'),
          size: TeiloKeySize.tall,
          fullWidth: true,
          onTap: () => context.go(signUpLocation),
        ),
        if (boot is BootServerUnreachable)
          TeiloKey(
            l10n.retry,
            key: const Key('welcome-retry'),
            fullWidth: true,
            onTap: () {
              unawaited(ref.read(bootControllerProvider.notifier).boot());
            },
          ),
        TeiloTextButton(
          l10n.serverAddressTitle,
          key: const Key('welcome-server'),
          variant: TeiloTextButtonVariant.quiet,
          onTap: () => context.go(serverLocation),
        ),
      ],
    );
  }
}

String _withRedirect(String path, String? redirect) {
  if (redirect == null || redirect.isEmpty) {
    return path;
  }
  return Uri(
    path: path,
    queryParameters: <String, String>{'redirect': redirect},
  ).toString();
}
