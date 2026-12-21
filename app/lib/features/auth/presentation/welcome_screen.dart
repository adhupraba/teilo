import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/config/server_host.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/stagger.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/auth/presentation/widgets/auth_scaffold.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

const double _wordmarkDotSize = TeiloSizes.minTouchTarget;

/// Welcome screen shown to signed-out users (`ui-spec.md` §5.2).
class WelcomeScreen extends ConsumerWidget {
  /// Creates the Welcome screen.
  const new({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final boot = ref.watch(bootControllerProvider);
    final redirect = authRedirectOf(context);
    final serverUrl =
        ref.read(authControllerProvider.notifier).serverUrl() ??
        ref.read(apiBaseUrlProvider);
    final host = serverHostLabel(serverUrl);

    final signInLocation = authLocation(TeiloRoutes.signIn, redirect: redirect);
    final signUpLocation = authLocation(TeiloRoutes.signUp, redirect: redirect);
    final serverLocation = authLocation(
      TeiloRoutes.server,
      redirect: redirect,
      from: TeiloRoutes.welcome,
    );

    return AuthScaffold(
      key: const Key('welcome-screen'),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          StaggeredEntrance(
            0,
            Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Container(
                      width: TeiloSizes.authBrandMark,
                      height: TeiloSizes.authBrandMark,
                      decoration: BoxDecoration(
                        color: TeiloColors.signal,
                        borderRadius: TeiloBorders.all(TeiloRadii.sm),
                      ),
                      alignment: Alignment.center,
                      child: Text(
                        l10n.brandMarkLetter,
                        style: TeiloTypography.groupTileMonogram,
                      ),
                    ),
                    const SizedBox(width: TeiloSpacing.x5),
                    Expanded(
                      child: Text(
                        l10n.welcomeBrandKicker.toUpperCase(),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TeiloTypography.labelMono,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: TeiloSpacing.x14),
                Semantics(
                  label: l10n.appTitle,
                  excludeSemantics: true,
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.end,
                    children: <Widget>[
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.centerLeft,
                          child: Text(
                            l10n.appTitle,
                            maxLines: 1,
                            style: TeiloTypography.authLogo,
                          ),
                        ),
                      ),
                      SizedBox(
                        width: _wordmarkDotSize,
                        child: Transform.translate(
                          offset: const Offset(0, TeiloSpacing.x1),
                          child: Text(
                            l10n.welcomeWordmarkDot,
                            style: TeiloTypography.authLogo.copyWith(
                              color: TeiloColors.signal,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: TeiloSpacing.x7),
                Text(l10n.welcomeTagline, style: TeiloTypography.bodyLede),
              ],
            ),
          ),
          const SizedBox(height: TeiloSpacing.x11),
          StaggeredEntrance(1, _WelcomeBento(l10n: l10n)),
          if (boot is BootServerUnreachable) ...<Widget>[
            const SizedBox(height: TeiloSpacing.x8),
            _WelcomeServerError(
              onRetry: () {
                unawaited(ref.read(bootControllerProvider.notifier).boot());
              },
              onOpenServer: () => context.push(serverLocation),
            ),
          ],
          const SizedBox(height: TeiloSpacing.x10),
          StaggeredEntrance(
            2,
            Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                TeiloCta(
                  l10n.signIn,
                  key: const Key('welcome-sign-in'),
                  onTap: () => context.push(signInLocation),
                ),
                const SizedBox(height: TeiloSpacing.x5),
                TeiloKey(
                  l10n.createAccount,
                  key: const Key('welcome-sign-up'),
                  size: TeiloKeySize.tall,
                  fullWidth: true,
                  onTap: () => context.push(signUpLocation),
                ),
                const SizedBox(height: TeiloSpacing.x4),
                TeiloTextButton(
                  l10n.welcomeServerEntry(host),
                  key: const Key('welcome-server'),
                  variant: TeiloTextButtonVariant.quiet,
                  onTap: () => context.push(serverLocation),
                ),
              ],
            ),
          ),
          const SizedBox(height: TeiloSpacing.x8),
          StaggeredEntrance(
            3,
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Flexible(
                  child: Text(
                    l10n.welcomeFooterOpenSource.toUpperCase(),
                    style: TeiloTypography.labelMonoSmall,
                  ),
                ),
                const SizedBox(width: TeiloSpacing.x4),
                Flexible(
                  child: Text(
                    l10n.welcomeFooterNoTelemetry.toUpperCase(),
                    textAlign: TextAlign.right,
                    style: TeiloTypography.labelMonoSmall,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _WelcomeBento extends StatelessWidget {
  const new({required this.l10n});

  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        ConstrainedBox(
          constraints: const BoxConstraints(
            minHeight: TeiloSizes.authBentoLargeHeight,
          ),
          child: TeiloTile(
            paper: true,
            borderRadius: TeiloRadii.xxl,
            padding: const EdgeInsets.all(TeiloSpacing.x8),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: <Widget>[
                Text(
                  l10n.welcomeBentoKicker.toUpperCase(),
                  style: TeiloTypography.inkOnPaper,
                ),
                const SizedBox(height: TeiloSpacing.x5),
                Text(
                  l10n.welcomeBentoTitle,
                  style: TeiloTypography.sectionHero.copyWith(
                    color: TeiloColors.ink,
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: TeiloSpacing.x5),
        IntrinsicHeight(
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              Expanded(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(
                    minHeight: TeiloSizes.authBentoSmallHeight,
                  ),
                  child: TeiloTile(
                    borderRadius: TeiloRadii.xxl,
                    padding: const EdgeInsets.all(TeiloSpacing.x7),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: <Widget>[
                        Text(
                          l10n.welcomeBentoOfflineKicker.toUpperCase(),
                          style: TeiloTypography.labelMono,
                        ),
                        const SizedBox(height: TeiloSpacing.x4),
                        Text(
                          l10n.welcomeBentoOfflineValue,
                          style: TeiloTypography.bigNumber,
                        ),
                        const SizedBox(height: TeiloSpacing.x4),
                        Text(
                          l10n.welcomeBentoOfflineCaption.toUpperCase(),
                          style: TeiloTypography.labelMonoSmall,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              const SizedBox(width: TeiloSpacing.x5),
              Expanded(
                child: Container(
                  constraints: const BoxConstraints(
                    minHeight: TeiloSizes.authBentoSmallHeight,
                  ),
                  padding: const EdgeInsets.all(TeiloSpacing.x7),
                  decoration: BoxDecoration(
                    color: TeiloColors.signal,
                    borderRadius: TeiloBorders.all(TeiloRadii.xxl),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(
                        l10n.welcomeBentoExactKicker.toUpperCase(),
                        style: TeiloTypography.labelMono.copyWith(
                          color: TeiloColors.ink,
                        ),
                      ),
                      const SizedBox(height: TeiloSpacing.x4),
                      Text(
                        l10n.welcomeBentoExactSymbol,
                        style: TeiloTypography.bigNumber.copyWith(
                          color: TeiloColors.ink,
                        ),
                      ),
                      const SizedBox(height: TeiloSpacing.x4),
                      Text(
                        l10n.welcomeBentoExactCaption.toUpperCase(),
                        style: TeiloTypography.labelMonoSmall.copyWith(
                          color: TeiloColors.ink72,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _WelcomeServerError extends StatelessWidget {
  const new({required this.onRetry, required this.onOpenServer});

  final VoidCallback onRetry;
  final VoidCallback onOpenServer;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return TeiloTile(
      key: const Key('server-unreachable'),
      padding: const EdgeInsets.all(TeiloSpacing.x6),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            l10n.serverUnreachable,
            style: TeiloTypography.bodyTileTitle.copyWith(
              color: TeiloColors.rose,
            ),
          ),
          const SizedBox(height: TeiloSpacing.x2),
          Text(l10n.serverUnreachableBody, style: TeiloTypography.bodySmall),
          const SizedBox(height: TeiloSpacing.x4),
          Wrap(
            spacing: TeiloSpacing.x4,
            runSpacing: TeiloSpacing.x2,
            children: <Widget>[
              TeiloKey(
                l10n.retry,
                key: const Key('welcome-retry'),
                size: TeiloKeySize.small,
                onTap: onRetry,
              ),
              TeiloKey(
                l10n.serverAddressTitle,
                key: const Key('welcome-error-server'),
                size: TeiloKeySize.small,
                onTap: onOpenServer,
              ),
            ],
          ),
        ],
      ),
    );
  }
}
