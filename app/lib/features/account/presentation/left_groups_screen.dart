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
import 'package:teilo/features/groups/presentation/widgets/icon_colour_picker.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Left groups list screen (`ui-spec.md` §5.24).
class LeftGroupsScreen extends ConsumerWidget {
  /// Creates the Left groups screen.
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

  void _openGroup(BuildContext context, String groupId) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      unawaited(router.push(TeiloRoutes.accountLeftGroup(groupId)));
    }
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final l10n = AppLocalizations.of(context)!;
    final rows =
        ref.watch(accountLeftGroupsProvider).value ??
        const <LeftGroupRowData>[];
    final padding = MediaQuery.paddingOf(context);
    final isIos = Theme.of(context).platform == TargetPlatform.iOS;
    final desiredTop = isIos
        ? TeiloSizes.safeContentTopIos
        : TeiloSizes.safeContentTopAndroid;
    final top = math.max(0, desiredTop - padding.top) + padding.top;
    final left = math.max(TeiloSpacing.screenHorizontal, padding.left);
    final right = math.max(TeiloSpacing.screenHorizontal, padding.right);
    final bottom = padding.bottom + TeiloSpacing.x20;

    return Scaffold(
      key: const Key('left-groups-screen'),
      backgroundColor: TeiloColors.graphite,
      body: SingleChildScrollView(
        key: const Key('left-groups-scroll'),
        padding: EdgeInsets.fromLTRB(left, top, right, bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            StaggeredEntrance(
              0,
              Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  _LeftGroupsTopBar(onBack: () => _goBack(context)),
                  const SizedBox(height: TeiloSpacing.x6),
                  Text(
                    l10n.leftGroupsKicker.toUpperCase(),
                    key: const Key('left-groups-kicker'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TeiloTypography.labelMono,
                  ),
                  const SizedBox(height: TeiloSpacing.x3),
                  Semantics(
                    header: true,
                    child: Text(
                      l10n.leftGroupsTitle,
                      key: const Key('left-groups-title'),
                      style: TeiloTypography.title,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: TeiloSpacing.x5),
            StaggeredEntrance(
              1,
              Text(
                l10n.leftGroupsLede,
                key: const Key('left-groups-lede'),
                style: TeiloTypography.bodyLede,
              ),
            ),
            if (rows.isEmpty)
              StaggeredEntrance(
                2,
                Padding(
                  padding: const EdgeInsets.only(top: TeiloSpacing.x7),
                  child: TeiloEmptyCard(
                    l10n.leftGroupsEmptyTitle,
                    l10n.leftGroupsEmptyBody,
                    key: const Key('left-groups-empty'),
                  ),
                ),
              )
            else ...<Widget>[
              const SizedBox(height: TeiloSpacing.x7),
              StaggeredEntrance(
                2,
                SettingsRowsTile(
                  children: <Widget>[
                    for (final row in rows)
                      _LeftGroupRow(
                        key: Key('left-group-row-${row.id}'),
                        row: row,
                        onTap: () => _openGroup(context, row.id),
                      ),
                  ],
                ),
              ),
              const SizedBox(height: TeiloSpacing.x4),
              Padding(
                padding: const EdgeInsets.symmetric(
                  horizontal: TeiloSpacing.x1,
                ),
                child: Text(
                  l10n.leftGroupsNote,
                  key: const Key('left-groups-note'),
                  style: TeiloTypography.hintText,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _LeftGroupsTopBar extends StatelessWidget {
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
          key: const Key('left-groups-back'),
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

class _LeftGroupRow extends StatelessWidget {
  const new({super.key, required this.row, required this.onTap});

  final LeftGroupRowData row;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final tone = groupToneForColor(row.color);
    final glyph = groupIconFor(row.icon);
    final monogram = groupMonogramFor(
      row.name,
      fallback: l10n.groupsMonogramFallback,
    );
    return TeiloInteractive(
      onTap: onTap,
      semanticLabel: l10n.leftGroupsRowAria(
        row.name,
        row.lastActivityLine,
        row.metaLine,
      ),
      borderRadius: TeiloBorders.all(TeiloRadii.xl),
      pressedScale: TeiloComponentMetrics.pressedScaleTile,
      minHeight: TeiloSizes.minTouchTarget,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: TeiloSpacing.listRowHorizontal,
          vertical: TeiloSpacing.listRowVertical,
        ),
        child: Row(
          children: <Widget>[
            TeiloGroupTile(tone: tone, icon: glyph, code: monogram),
            const SizedBox(width: TeiloSpacing.x6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    row.name,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TeiloTypography.bodyGroupName,
                  ),
                  const SizedBox(height: TeiloSpacing.x1),
                  Text(
                    row.lastActivityLine,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TeiloTypography.bodySmall,
                  ),
                  const SizedBox(height: TeiloSpacing.x1),
                  Text(
                    row.metaLine.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TeiloTypography.labelMonoSmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: TeiloSpacing.x6),
            Column(
              crossAxisAlignment: CrossAxisAlignment.end,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  l10n.leftGroupsReadOnly,
                  maxLines: 1,
                  style: TeiloTypography.rowAmount.copyWith(
                    color: TeiloColors.muted,
                  ),
                ),
                const SizedBox(height: TeiloSpacing.x1),
                Text(
                  l10n.leftGroupsLeft.toUpperCase(),
                  maxLines: 1,
                  style: TeiloTypography.labelMonoSmall,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
