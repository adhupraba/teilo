import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/stagger.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/expenses/data/expenses_repository.dart'
    show expenseDeletedNoticeProvider;
import 'package:teilo/features/expenses/presentation/add_expense_sheet.dart';
import 'package:teilo/features/groups/data/group_detail_repository.dart';
import 'package:teilo/features/groups/presentation/expenses_tab.dart';
import 'package:teilo/features/groups/presentation/widgets/balance_hero.dart';
import 'package:teilo/features/groups/presentation/widgets/group_header.dart';
import 'package:teilo/features/settle/presentation/balances_tab.dart';
import 'package:teilo/features/settle/presentation/payments_tab.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Group detail shell (`ui-spec.md` §5.11).
class GroupDetailScreen extends ConsumerStatefulWidget {
  /// Creates the Group detail screen for [groupId].
  const new({
    super.key,
    required this.groupId,
    this.initialTab,
    this.left = false,
  });

  /// Group identifier from the route path.
  final String groupId;

  /// Initial tab from the route query or payments alias.
  final String? initialTab;

  /// Forces read-only left-group mode even if the membership is still active.
  final bool left;

  @override
  ConsumerState<GroupDetailScreen> createState() => _GroupDetailScreenState();
}

class _GroupDetailScreenState extends ConsumerState<GroupDetailScreen> {
  late String _tab;

  @override
  void initState() {
    super.initState();
    _tab = _normalizeTab(widget.initialTab);
  }

  @override
  void didUpdateWidget(covariant GroupDetailScreen oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.groupId != widget.groupId ||
        oldWidget.initialTab != widget.initialTab) {
      _tab = _normalizeTab(widget.initialTab);
    }
  }

  String _normalizeTab(String? raw) {
    return raw == 'balances' || raw == 'payments' ? raw! : 'expenses';
  }

  void _goBack() {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      if (router.canPop()) {
        router.pop();
      } else {
        router.go(TeiloRoutes.groups);
      }
      return;
    }
    Navigator.maybePop(context);
  }

  void _pushChild(String segment) {
    final router = GoRouter.maybeOf(context);
    if (router == null) {
      return;
    }
    final encoded = Uri.encodeComponent(widget.groupId);
    unawaited(router.push('${TeiloRoutes.groups}/$encoded/$segment'));
  }

  Future<void> _openAddExpense(GroupDetailData data) async {
    final result = await showAddExpenseSheet(
      context,
      groupId: data.group.id,
      groupName: data.group.name,
      currency: data.currency,
      memberIds: data.members
          .where((member) => member.leftAt == null)
          .map((member) => member.userId)
          .toList(),
      profiles: data.profiles,
      currentUserId: data.currentUserId,
    );
    if (result != null && mounted && _tab != 'expenses') {
      setState(() {
        _tab = 'expenses';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final state = ref.watch(groupDetailProvider(widget.groupId));
    final sync = ref.watch(syncControllerProvider);
    final deletedNoticeGroupId = ref.watch(expenseDeletedNoticeProvider);
    final showDeletedNotice = deletedNoticeGroupId == widget.groupId;
    final data = state.data;
    final padding = MediaQuery.paddingOf(context);
    final isIos = Theme.of(context).platform == TargetPlatform.iOS;
    final desiredTop = isIos
        ? TeiloSizes.safeContentTopIos
        : TeiloSizes.safeContentTopAndroid;
    final top = math.max(0, desiredTop - padding.top) + padding.top;
    final left = math.max(TeiloSpacing.screenHorizontal, padding.left);
    final right = math.max(TeiloSpacing.screenHorizontal, padding.right);
    final bottom = padding.bottom + TeiloSpacing.tabRootBottomPadding;

    if (data == null) {
      return Scaffold(
        key: const Key('group-detail-screen'),
        backgroundColor: TeiloColors.graphite,
        body: SingleChildScrollView(
          key: const Key('group-detail-loading-scroll'),
          padding: EdgeInsets.fromLTRB(left, top, right, bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _TopBar(
                title: widget.left
                    ? l10n.groupTopbarLeft
                    : l10n.groupDetailTitle,
                left: widget.left,
                onBack: _goBack,
              ),
              if (widget.left) ...<Widget>[
                const SizedBox(height: TeiloSpacing.x4),
                const StaggeredEntrance(1, _ReadOnlyBar()),
              ],
              const SizedBox(height: TeiloSpacing.x8),
              if (state.isError)
                _UnknownGroupErrorCard(
                  onRetry: () {
                    unawaited(
                      ref
                          .read(groupDetailProvider(widget.groupId).notifier)
                          .retry(),
                    );
                  },
                )
              else
                const _UnknownGroupLoadingCard(),
            ],
          ),
        ),
      );
    }

    final syncing = sync.status is SyncSyncing;
    final leftMode = data.left || widget.left;
    final showFab = !leftMode && _tab != 'payments';
    final title = leftMode
        ? l10n.groupTopbarLeft
        : l10n.groupTopbarTitle(data.group.currency);

    return Scaffold(
      key: const Key('group-detail-screen'),
      backgroundColor: TeiloColors.graphite,
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          SingleChildScrollView(
            key: const Key('group-detail-scroll'),
            padding: EdgeInsets.fromLTRB(left, top, right, bottom),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                StaggeredEntrance(
                  0,
                  _TopBar(
                    title: title,
                    left: leftMode,
                    onBack: _goBack,
                    onStats: () => _pushChild('stats'),
                    onSettings: () => _pushChild('settings'),
                  ),
                ),
                if (leftMode) ...<Widget>[
                  const SizedBox(height: TeiloSpacing.x4),
                  const StaggeredEntrance(1, _ReadOnlyBar()),
                ],
                const SizedBox(height: TeiloSpacing.x6),
                StaggeredEntrance(2, GroupHeader(data: data)),
                const SizedBox(height: TeiloSpacing.x7),
                StaggeredEntrance(
                  3,
                  BalanceHero(
                    netMinor: data.netMinor,
                    currency: data.currency,
                    simplifyDebts: data.group.simplifyDebts,
                    left: leftMode,
                    hasRows: data.hasRows,
                    peopleWhoOweYou: data.peopleWhoOweYou,
                    syncing: syncing,
                  ),
                ),
                const SizedBox(height: TeiloSpacing.x7),
                StaggeredEntrance(
                  4,
                  TeiloSegmented<String>(
                    <TeiloSegmentOption<String>>[
                      TeiloSegmentOption<String>(
                        value: 'expenses',
                        label: l10n.groupTabExpenses,
                      ),
                      TeiloSegmentOption<String>(
                        value: 'balances',
                        label: l10n.groupTabBalances,
                      ),
                      TeiloSegmentOption<String>(
                        value: 'payments',
                        label: l10n.groupTabPayments,
                      ),
                    ],
                    _tab,
                    (value) {
                      setState(() {
                        _tab = value;
                      });
                    },
                  ),
                ),
                _buildTabBody(data, readOnly: leftMode),
              ],
            ),
          ),
          if (showFab)
            Positioned(
              right: isIos
                  ? TeiloSizes.fabIosRight
                  : TeiloSizes.fabAndroidRight,
              bottom: isIos
                  ? TeiloSizes.fabIosBottom
                  : TeiloSizes.fabAndroidBottom,
              child: _AddExpenseFab(
                key: const Key('group-fab'),
                isIos: isIos,
                onTap: () => unawaited(_openAddExpense(data)),
              ),
            ),
          if (showDeletedNotice)
            Positioned(
              left: TeiloSpacing.x6,
              right: TeiloSpacing.x6,
              bottom: padding.bottom + TeiloSpacing.x12,
              child: TeiloNoticeToast(l10n.expenseDeletedNotice, () {
                ref.read(expenseDeletedNoticeProvider.notifier).dismiss();
              }, key: const Key('expense-deleted-notice')),
            ),
        ],
      ),
    );
  }

  Widget _buildTabBody(GroupDetailData data, {required bool readOnly}) {
    switch (_tab) {
      case 'balances':
        return BalancesTab(
          key: const Key('group-tab-balances'),
          groupId: widget.groupId,
          data: data,
          readOnly: readOnly,
        );
      case 'payments':
        return PaymentsTab(
          key: const Key('group-tab-payments'),
          groupId: widget.groupId,
          data: data,
          readOnly: readOnly,
        );
      default:
        return ExpensesTab(
          key: const Key('group-tab-expenses'),
          groupId: widget.groupId,
          data: data,
          readOnly: readOnly,
        );
    }
  }
}

class _TopBar extends StatelessWidget {
  const new({
    required this.title,
    required this.onBack,
    this.left = false,
    this.onStats,
    this.onSettings,
  });

  final String title;
  final VoidCallback onBack;
  final bool left;
  final VoidCallback? onStats;
  final VoidCallback? onSettings;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isIos = Theme.of(context).platform == TargetPlatform.iOS;
    final backIcon = isIos ? LucideIcons.chevronLeft : LucideIcons.arrowLeft;
    final Widget actions;
    if (onStats == null) {
      actions = left
          ? const _ReadOnlyLockKey()
          : const SizedBox(width: TeiloSizes.minTouchTarget);
    } else {
      actions = Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          TeiloKey(
            '',
            key: const Key('group-stats'),
            icon: LucideIcons.chartPie,
            semanticLabel: l10n.groupStatsTitle,
            onTap: onStats,
          ),
          const SizedBox(width: TeiloSpacing.x4),
          if (left)
            const _ReadOnlyLockKey()
          else
            TeiloKey(
              '',
              key: const Key('group-settings'),
              icon: LucideIcons.ellipsis,
              semanticLabel: l10n.groupSettingsTitle,
              onTap: onSettings,
            ),
        ],
      );
    }
    return Row(
      children: <Widget>[
        TeiloKey(
          '',
          key: const Key('group-back'),
          icon: backIcon,
          semanticLabel: l10n.back,
          onTap: onBack,
        ),
        Expanded(
          child: Center(
            child: Text(
              title.toUpperCase(),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TeiloTypography.labelMono,
            ),
          ),
        ),
        const SizedBox(width: TeiloSpacing.x4),
        actions,
      ],
    );
  }
}

class _ReadOnlyLockKey extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Semantics(
      key: const Key('group-readonly-lock'),
      container: true,
      label: l10n.groupReadOnlyKicker,
      excludeSemantics: true,
      child: const SizedBox(
        width: TeiloSizes.minTouchTarget,
        height: TeiloSizes.minTouchTarget,
        child: Center(
          child: CustomPaint(
            painter: _DashedLockPainter(radius: TeiloRadii.key),
            child: SizedBox(
              width: TeiloSizes.key,
              height: TeiloSizes.key,
              child: Center(
                child: Icon(
                  LucideIcons.lock,
                  size: TeiloSizes.iconSmall,
                  color: TeiloColors.muted,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _DashedLockPainter extends CustomPainter {
  const new({required this.radius});

  final double radius;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = TeiloComponentMetrics.checkboxBorderWidth
      ..color = TeiloColors.lineStrong;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Offset.zero & size,
          Radius.elliptical(radius, radius),
        ),
      );
    const dash = TeiloSpacing.x3;
    const gap = TeiloSpacing.x2;
    for (final metric in path.computeMetrics()) {
      var distance = 0.0;
      while (distance < metric.length) {
        final end = math.min(distance + dash, metric.length);
        canvas.drawPath(metric.extractPath(distance, end), paint);
        distance += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _DashedLockPainter oldDelegate) {
    return oldDelegate.radius != radius;
  }
}

class _ReadOnlyBar extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: TeiloSpacing.x6,
        vertical: TeiloSpacing.x5,
      ),
      decoration: BoxDecoration(
        color: TeiloColors.paper.withValues(alpha: TeiloAlphas.inkTint),
        borderRadius: TeiloBorders.all(TeiloRadii.key),
        border: Border.all(color: TeiloColors.lineHairline),
      ),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Text(
            l10n.groupReadOnlyKicker.toUpperCase(),
            style: TeiloTypography.labelMono.copyWith(color: TeiloColors.paper),
          ),
          const SizedBox(width: TeiloSpacing.x5),
          Expanded(
            child: Text(
              l10n.groupReadOnlyBody,
              style: TeiloTypography.hintText,
            ),
          ),
        ],
      ),
    );
  }
}

class _UnknownGroupLoadingCard extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return TeiloTile(
      key: const Key('group-detail-loading'),
      padding: const EdgeInsets.all(TeiloSpacing.x8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          const TeiloSkeleton(height: TeiloSizes.avatarLarge),
          const SizedBox(height: TeiloSpacing.x4),
          Text(l10n.groupLoadLoading, style: TeiloTypography.labelMono),
        ],
      ),
    );
  }
}

class _UnknownGroupErrorCard extends StatelessWidget {
  const new({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return TeiloTile(
      key: const Key('group-detail-error'),
      padding: const EdgeInsets.all(TeiloSpacing.x8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            l10n.groupLoadErrorKicker.toUpperCase(),
            style: TeiloTypography.labelMono,
          ),
          const SizedBox(height: TeiloSpacing.x4),
          Text(l10n.groupLoadErrorBody, style: TeiloTypography.emptyBody),
          const SizedBox(height: TeiloSpacing.x5),
          Align(
            alignment: Alignment.centerLeft,
            child: IntrinsicWidth(
              child: TeiloKey(
                l10n.retry,
                key: const Key('group-detail-retry'),
                variant: TeiloKeyVariant.signal,
                onTap: onRetry,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AddExpenseFab extends StatefulWidget {
  const new({super.key, required this.isIos, required this.onTap});

  final bool isIos;
  final VoidCallback onTap;

  @override
  State<_AddExpenseFab> createState() => _AddExpenseFabState();
}

class _AddExpenseFabState extends State<_AddExpenseFab>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _configured = false;
  bool _reduced = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, value: 1);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final motion = TeiloMotion.resolve(context);
    _reduced = motion.reducedMotion;
    if (_reduced) {
      _controller
        ..stop()
        ..value = 1;
      return;
    }
    if (_configured) {
      return;
    }
    _configured = true;
    _controller.duration = motion.pop;
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final size = widget.isIos ? TeiloSizes.fabIos : TeiloSizes.fabAndroid;
    final radius = widget.isIos
        ? TeiloBorders.all(TeiloRadii.pill)
        : TeiloBorders.all(TeiloRadii.groupTileLarge);
    final button = TeiloInteractive(
      onTap: widget.onTap,
      semanticLabel: l10n.groupAddExpense,
      borderRadius: radius,
      pressedScale: TeiloComponentMetrics.pressedScaleCta,
      minWidth: TeiloSizes.minTouchTarget,
      minHeight: TeiloSizes.minTouchTarget,
      child: Container(
        width: size,
        height: size,
        decoration: BoxDecoration(
          color: TeiloColors.signal,
          borderRadius: radius,
          boxShadow: const <BoxShadow>[TeiloShadows.cta],
        ),
        alignment: Alignment.center,
        child: const Icon(
          LucideIcons.plus,
          size: TeiloSizes.iconFab,
          color: TeiloColors.ink,
        ),
      ),
    );
    if (_reduced) {
      return button;
    }
    return ScaleTransition(
      scale: _controller.drive(
        Tween<double>(
          begin: TeiloComponentMetrics.pulseScale,
          end: 1,
        ).chain(CurveTween(curve: TeiloMotion.resolve(context).springCurve)),
      ),
      child: button,
    );
  }
}
