import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/stagger.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/account/data/account_repository.dart';
import 'package:teilo/features/account/presentation/widgets/settings_row.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';
import 'package:url_launcher/url_launcher.dart';

/// Opens external links from the About screen.
typedef ExternalLinkOpener = Future<bool> Function(Uri url);

/// Repository and source URL shown by the Licence row.
const String aboutSourceUrl = 'https://github.com/adhupraba/teilo';

/// Privacy document URL shown by the Privacy row.
const String aboutPrivacyUrl =
    'https://github.com/adhupraba/teilo/blob/main/docs/privacy.md';

/// SIL Open Font License URL shown by the Fonts row.
const String aboutFontsLicenceUrl = 'https://openfontlicense.org';

/// Launches an external URL in the platform browser/handler.
Future<bool> openExternalLink(Uri url) async {
  try {
    return await launchUrl(url, mode: LaunchMode.externalApplication);
  } on Object {
    return false;
  }
}

/// Provides the injectable external URL opener used by About links.
final Provider<ExternalLinkOpener> externalLinkOpenerProvider =
    Provider<ExternalLinkOpener>((ref) => openExternalLink);

/// About screen (`ui-spec.md` §5.30).
class AboutScreen extends ConsumerWidget {
  /// Creates the About screen.
  const new({super.key});

  void _goBack(BuildContext context) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      if (router.canPop()) {
        router.pop();
      } else {
        router.go(TeiloRoutes.account);
      }
      return;
    }
    Navigator.maybePop(context);
  }

  Future<void> _launch(BuildContext context, WidgetRef ref, String url) async {
    await ref.read(externalLinkOpenerProvider)(Uri.parse(url));
  }

  Future<void> _openNotices(
    BuildContext context,
    WidgetRef ref,
    AccountAboutInfo info,
  ) {
    final motion = TeiloMotion.resolve(context);
    return showGeneralDialog<void>(
      context: context,
      barrierColor: TeiloColors.graphite.withValues(alpha: TeiloAlphas.none),
      transitionDuration: motion.standard,
      pageBuilder: (dialogContext, animation, secondaryAnimation) {
        return Material(
          type: MaterialType.transparency,
          child: _NoticesSheet(
            info: info,
            onOpenLink: (url) =>
                ref.read(externalLinkOpenerProvider)(Uri.parse(url)),
            onClose: () => Navigator.of(dialogContext).pop(),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final aboutAsync = ref.watch(aboutInfoProvider);
    final info = aboutAsync.value;
    final notices = info?.notices ?? const <ThirdPartyNotice>[];
    final padding = MediaQuery.paddingOf(context);
    final isIos = Theme.of(context).platform == TargetPlatform.iOS;
    final desiredTop = isIos
        ? TeiloSizes.safeContentTopIos
        : TeiloSizes.safeContentTopAndroid;
    final top = math.max(0, desiredTop - padding.top) + padding.top;
    final left = math.max(TeiloSpacing.screenHorizontal, padding.left);
    final right = math.max(TeiloSpacing.screenHorizontal, padding.right);
    final bottom = padding.bottom + TeiloSpacing.x20;
    final buildLine = info == null
        ? ''
        : info.devBuild
        ? l10n.aboutDevBuildHost(info.serverHost)
        : l10n.aboutHost(info.serverHost);

    return Scaffold(
      key: const Key('account-about-screen'),
      backgroundColor: TeiloColors.graphite,
      body: SingleChildScrollView(
        key: const Key('about-scroll'),
        padding: EdgeInsets.fromLTRB(left, top, right, bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            StaggeredEntrance(
              0,
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _AboutTopBar(onBack: () => _goBack(context)),
                  const SizedBox(height: TeiloSpacing.x6),
                  Text(
                    l10n.aboutKicker.toUpperCase(),
                    key: const Key('about-kicker'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TeiloTypography.labelMono,
                  ),
                  const SizedBox(height: TeiloSpacing.x3),
                  Semantics(
                    header: true,
                    child: Text(
                      l10n.aboutHeading,
                      key: const Key('about-title'),
                      style: TeiloTypography.title,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: TeiloSpacing.x5),
            StaggeredEntrance(
              1,
              TeiloTile(
                key: const Key('about-hero'),
                paper: true,
                padding: const EdgeInsets.all(TeiloSpacing.x8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      l10n.appTitle.toUpperCase(),
                      key: const Key('about-app-name'),
                      style: TeiloTypography.inkOnPaper,
                    ),
                    const SizedBox(height: TeiloSpacing.x2),
                    Text(
                      info?.version ?? '',
                      key: const Key('about-version'),
                      maxLines: 1,
                      style: TeiloTypography.statsAmount,
                    ),
                    const SizedBox(height: TeiloSpacing.x2),
                    Text(
                      buildLine.toUpperCase(),
                      key: const Key('about-build-line'),
                      maxLines: 2,
                      overflow: TextOverflow.ellipsis,
                      style: TeiloTypography.inkOnPaper,
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: TeiloSpacing.x5),
            StaggeredEntrance(
              2,
              SettingsRowsTile(
                children: <Widget>[
                  SettingsRow(
                    key: const Key('about-licence'),
                    showChevron: false,
                    title: l10n.aboutLicenceTitle,
                    subtitle: l10n.aboutLicenceSub,
                    onTap: () =>
                        unawaited(_launch(context, ref, aboutSourceUrl)),
                  ),
                  SettingsRow(
                    key: const Key('about-third-party'),
                    showChevron: false,
                    title: l10n.aboutThirdPartyTitle,
                    subtitle: l10n.aboutThirdPartySub,
                    onTap: info == null
                        ? null
                        : () => unawaited(_openNotices(context, ref, info)),
                  ),
                  SettingsRow(
                    key: const Key('about-fonts'),
                    showChevron: false,
                    title: l10n.aboutFontsTitle,
                    subtitle: l10n.aboutFontsSub,
                    onTap: () =>
                        unawaited(_launch(context, ref, aboutFontsLicenceUrl)),
                  ),
                  SettingsRow(
                    key: const Key('about-privacy'),
                    showChevron: false,
                    title: l10n.aboutPrivacyTitle,
                    subtitle: l10n.aboutPrivacySub,
                    onTap: () =>
                        unawaited(_launch(context, ref, aboutPrivacyUrl)),
                  ),
                ],
              ),
            ),
            const SizedBox(height: TeiloSpacing.x4),
            StaggeredEntrance(
              3,
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: TeiloSpacing.x1,
                ),
                child: Text(
                  l10n.aboutNote,
                  key: const Key('about-note'),
                  style: TeiloTypography.hintText,
                ),
              ),
            ),
            if (aboutAsync.hasError) ...<Widget>[
              const SizedBox(height: TeiloSpacing.x4),
              Text(
                l10n.aboutNoticesLoadError,
                key: const Key('about-error'),
                style: TeiloTypography.labelMonoSmall.copyWith(
                  color: TeiloColors.rose,
                ),
              ),
            ],
            if (notices.isEmpty && info != null)
              Padding(
                padding: const EdgeInsets.only(top: TeiloSpacing.x4),
                child: Text(
                  l10n.aboutNoticesEmpty,
                  key: const Key('about-notices-empty-hint'),
                  style: TeiloTypography.labelMonoSmall,
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _AboutTopBar extends StatelessWidget {
  const new({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isIos = Theme.of(context).platform == TargetPlatform.iOS;
    final backIcon = isIos ? LucideIcons.chevronLeft : LucideIcons.arrowLeft;
    return Row(
      children: <Widget>[
        TeiloKey(
          '',
          key: const Key('about-back'),
          icon: backIcon,
          semanticLabel: l10n.back,
          onTap: onBack,
        ),
        Expanded(
          child: Center(
            child: Text(
              l10n.tabAccount.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TeiloTypography.labelMono,
            ),
          ),
        ),
        const SizedBox(width: TeiloSizes.minTouchTarget),
      ],
    );
  }
}

class _NoticesSheet extends StatelessWidget {
  const new({
    required this.info,
    required this.onOpenLink,
    required this.onClose,
  });

  final AccountAboutInfo info;
  final Future<bool> Function(String url) onOpenLink;
  final VoidCallback onClose;

  String _subtitle(AppLocalizations l10n, ThirdPartyNotice notice) {
    final version = notice.version;
    if (version != null) {
      return '${l10n.aboutNoticeVersion(version)} · ${notice.licence}';
    }
    return notice.licence;
  }

  Widget _rows(
    BuildContext context,
    AppLocalizations l10n,
    List<ThirdPartyNotice> entries,
  ) {
    return SettingsRowsTile(
      children: <Widget>[
        for (final notice in entries)
          SettingsRow(
            key: Key('about-notice-${notice.package}'),
            showChevron: false,
            semanticLabel: notice.hasExternalSource
                ? l10n.aboutSourceAria(notice.name)
                : null,
            title: notice.name,
            subtitle: _subtitle(l10n, notice),
            trailing: notice.hasExternalSource
                ? const Icon(
                    LucideIcons.externalLink,
                    size: TeiloSizes.iconSmall,
                    color: TeiloColors.faint,
                  )
                : null,
            onTap: notice.hasExternalSource
                ? () => unawaited(onOpenLink(notice.source))
                : null,
          ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final fontsIcons = info.notices
        .where((notice) => notice.isFontOrIcon)
        .toList(growable: false);
    final packages = info.notices
        .where((notice) => !notice.isFontOrIcon)
        .toList(growable: false);
    return TeiloSheet(
      key: const Key('about-notices-sheet'),
      title: l10n.aboutNoticesTitle,
      cancelLabel: l10n.done,
      onCancel: onClose,
      onDismiss: onClose,
      dismissSemanticLabel: l10n.dismiss,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          if (info.notices.isEmpty)
            TeiloEmptyCard(l10n.aboutNoticesEmpty, l10n.aboutNoticesEmpty)
          else ...<Widget>[
            if (fontsIcons.isNotEmpty) ...<Widget>[
              Padding(
                padding: const EdgeInsets.only(
                  bottom: TeiloSpacing.x4,
                  left: TeiloSpacing.x1,
                ),
                child: Text(
                  l10n.aboutNoticesFontsIcons.toUpperCase(),
                  style: TeiloTypography.labelMono,
                ),
              ),
              _rows(context, l10n, fontsIcons),
            ],
            if (packages.isNotEmpty) ...<Widget>[
              const SizedBox(height: TeiloSpacing.x8),
              Padding(
                padding: const EdgeInsets.only(
                  bottom: TeiloSpacing.x4,
                  left: TeiloSpacing.x1,
                ),
                child: Text(
                  l10n.aboutNoticesPackages.toUpperCase(),
                  style: TeiloTypography.labelMono,
                ),
              ),
              _rows(context, l10n, packages),
            ],
          ],
        ],
      ),
    );
  }
}
