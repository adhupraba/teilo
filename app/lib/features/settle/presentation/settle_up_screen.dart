import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/core/ledger/debt_simplifier.dart';
import 'package:teilo/core/time/operational_timings.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/stagger.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/groups/data/group_detail_repository.dart';
import 'package:teilo/features/settle/data/settle_repository.dart';
import 'package:teilo/features/settle/presentation/custom_payment_sheet.dart';
import 'package:teilo/features/settle/presentation/record_payment_sheet.dart';
import 'package:teilo/features/settle/presentation/widgets/payment_lane.dart';
import 'package:teilo/features/settle/presentation/widgets/settlement_row.dart';
import 'package:teilo/features/settle/presentation/widgets/stand_where_card.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Settle up screen with plan toggle, lanes, who-stands cards and record all.
class SettleUpScreen extends ConsumerStatefulWidget {
  /// Creates the Settle up screen for [groupId].
  const new({super.key, required this.groupId});

  /// Group identifier from the route path.
  final String groupId;

  @override
  ConsumerState<SettleUpScreen> createState() => _SettleUpScreenState();
}

class _SettleUpScreenState extends ConsumerState<SettleUpScreen> {
  bool _recordingAll = false;
  int _recordingCount = 0;
  Timer? _overlayTimer;
  bool _leftRedirectScheduled = false;

  @override
  void dispose() {
    _overlayTimer?.cancel();
    super.dispose();
  }

  void _goBack() {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      if (router.canPop()) {
        router.pop();
      } else {
        router.go(TeiloRoutes.group(widget.groupId));
      }
      return;
    }
    Navigator.maybePop(context);
  }

  void _returnToPayments() {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.go(TeiloRoutes.group(widget.groupId, tab: 'payments'));
      return;
    }
    final navigator = Navigator.maybeOf(context);
    if (navigator != null && navigator.canPop()) {
      navigator.pop();
    }
  }

  Future<void> _openLane(Transfer transfer, BalancesData balances) async {
    final id = await showRecordOnePaymentSheet(
      context,
      groupId: widget.groupId,
      transfer: transfer,
      simplify: balances.simplify,
      currency: balances.currency,
      profiles: balances.profiles,
      currentUserId: balances.currentUserId,
    );
    if (id == null || !mounted) {
      return;
    }
    ref.read(paymentFlashProvider.notifier).flash(<String>[id]);
    _returnToPayments();
  }

  Future<void> _openCustom(BalancesData balances) async {
    final id = await showCustomPaymentSheet(
      context,
      groupId: widget.groupId,
      groupName: balances.group.name,
      currency: balances.currency,
      memberIds: balances.memberIds,
      profiles: balances.profiles,
      currentUserId: balances.currentUserId,
      initialTransfer: balances.plan.isEmpty ? null : balances.plan.first,
    );
    if (id == null || !mounted) {
      return;
    }
    ref.read(paymentFlashProvider.notifier).flash(<String>[id]);
    _returnToPayments();
  }

  void _startRecordAll(BalancesData balances) {
    if (_recordingAll || balances.plan.isEmpty) {
      return;
    }
    final plan = List<Transfer>.of(balances.plan);
    setState(() {
      _recordingAll = true;
      _recordingCount = plan.length;
    });
    _overlayTimer = Timer(
      OperationalTimings.settleRecordedOverlayHold,
      () async {
        try {
          final ids = await ref
              .read(settleRepositoryProvider)
              .recordAll(widget.groupId, plan);
          if (!mounted) {
            return;
          }
          ref.read(paymentFlashProvider.notifier).flash(ids);
          _returnToPayments();
        } on Object {
          if (mounted) {
            setState(() {
              _recordingAll = false;
            });
          }
        }
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final state = ref.watch(groupDetailProvider(widget.groupId));
    final data = state.data;
    final padding = MediaQuery.paddingOf(context);
    final isIos = Theme.of(context).platform == TargetPlatform.iOS;
    final desiredTop = isIos
        ? TeiloSizes.safeContentTopIos
        : TeiloSizes.safeContentTopAndroid;
    final top = math.max(0, desiredTop - padding.top) + padding.top;
    final left = math.max(TeiloSpacing.screenHorizontal, padding.left);
    final right = math.max(TeiloSpacing.screenHorizontal, padding.right);
    final bottom = padding.bottom + TeiloSizes.ctaHeight + TeiloSpacing.x31;

    if (data == null) {
      return Scaffold(
        key: const Key('settle-up-screen'),
        backgroundColor: TeiloColors.graphite,
        body: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(left, top, right, bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _SettleTopBar(
                title: l10n.settleUpTitle.toUpperCase(),
                onBack: _goBack,
              ),
              const SizedBox(height: TeiloSpacing.x8),
              if (state.isError)
                _SettleErrorCard(
                  onRetry: () {
                    unawaited(
                      ref
                          .read(groupDetailProvider(widget.groupId).notifier)
                          .retry(),
                    );
                  },
                )
              else
                const _SettleLoadingCard(),
            ],
          ),
        ),
      );
    }

    if (data.left) {
      if (!_leftRedirectScheduled) {
        _leftRedirectScheduled = true;
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (!mounted) {
            return;
          }
          final router = GoRouter.maybeOf(context);
          if (router != null) {
            router.go(TeiloRoutes.group(widget.groupId, tab: 'balances'));
          }
        });
      }
      return Scaffold(
        key: const Key('settle-up-screen'),
        backgroundColor: TeiloColors.graphite,
        body: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(left, top, right, bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _SettleTopBar(
                title: l10n
                    .settleTopbarTitle(data.group.name, data.currency.code)
                    .toUpperCase(),
                onBack: _goBack,
              ),
              const SizedBox(height: TeiloSpacing.x8),
              Text(l10n.settleUpTitle, style: TeiloTypography.title),
              const SizedBox(height: TeiloSpacing.x5),
              TeiloTile(
                key: const Key('settle-readonly-card'),
                padding: const EdgeInsets.all(TeiloSpacing.x8),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Text(
                      l10n.groupReadOnlyKicker.toUpperCase(),
                      style: TeiloTypography.labelMono,
                    ),
                    const SizedBox(height: TeiloSpacing.x4),
                    Text(
                      l10n.groupReadOnlyBody,
                      style: TeiloTypography.bodyLede,
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      );
    }

    final asyncBalances = ref.watch(balancesProvider(widget.groupId));
    final balances = asyncBalances.value;
    if (balances == null) {
      return Scaffold(
        key: const Key('settle-up-screen'),
        backgroundColor: TeiloColors.graphite,
        body: SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(left, top, right, bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _SettleTopBar(
                title: l10n
                    .settleTopbarTitle(data.group.name, data.currency.code)
                    .toUpperCase(),
                onBack: _goBack,
              ),
              const SizedBox(height: TeiloSpacing.x8),
              const _SettleLoadingCard(),
            ],
          ),
        ),
      );
    }

    final plan = balances.plan;
    final planCount = plan.length;
    final motion = TeiloMotion.resolve(context);
    const toggleWidth = TeiloSizes.key * 4;
    final planNote = balances.simplify
        ? (balances.directPlan.length > balances.simplifiedPlan.length
              ? l10n.settlePlanNoteSimplifiedSaves(
                  balances.simplifiedPlan.length,
                  balances.directPlan.length - balances.simplifiedPlan.length,
                )
              : l10n.settlePlanNoteSimplifiedMinimal(
                  balances.simplifiedPlan.length,
                ))
        : l10n.settlePlanNoteDirect(balances.directPlan.length);

    final standRows = balances.netRows
        .where((row) => row.netMinor != 0)
        .toList();

    return Scaffold(
      key: const Key('settle-up-screen'),
      backgroundColor: TeiloColors.graphite,
      body: Stack(
        fit: StackFit.expand,
        children: <Widget>[
          SingleChildScrollView(
            key: const Key('settle-up-scroll'),
            padding: EdgeInsets.fromLTRB(left, top, right, bottom),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                StaggeredEntrance(
                  0,
                  _SettleTopBar(
                    title: l10n
                        .settleTopbarTitle(data.group.name, data.currency.code)
                        .toUpperCase(),
                    onBack: _goBack,
                  ),
                ),
                const SizedBox(height: TeiloSpacing.x6),
                StaggeredEntrance(
                  1,
                  Text(l10n.settleUpTitle, style: TeiloTypography.title),
                ),
                const SizedBox(height: TeiloSpacing.x4),
                StaggeredEntrance(
                  2,
                  Text(l10n.settleLede, style: TeiloTypography.bodyLede),
                ),
                const SizedBox(height: TeiloSpacing.x6),
                StaggeredEntrance(
                  3,
                  TeiloTile(
                    key: const Key('settle-plan-card'),
                    padding: const EdgeInsets.fromLTRB(
                      TeiloSpacing.x8,
                      TeiloSpacing.x8,
                      TeiloSpacing.x8,
                      TeiloSpacing.x5,
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        Row(
                          children: <Widget>[
                            Expanded(
                              child: Text(
                                l10n.settlePlanCardTitle.toUpperCase(),
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: TeiloTypography.labelMono,
                              ),
                            ),
                            const SizedBox(width: TeiloSpacing.x4),
                            SizedBox(
                              width: toggleWidth,
                              child: TeiloSegmented<String>(
                                key: const Key('settle-plan-toggle'),
                                <TeiloSegmentOption<String>>[
                                  TeiloSegmentOption<String>(
                                    value: 'simplified',
                                    label: l10n.settlePlanSimplified,
                                  ),
                                  TeiloSegmentOption<String>(
                                    value: 'direct',
                                    label: l10n.settlePlanDirect,
                                  ),
                                ],
                                balances.simplify ? 'simplified' : 'direct',
                                (value) {
                                  final next = value == 'simplified';
                                  if (next == balances.simplify) {
                                    return;
                                  }
                                  unawaited(
                                    ref
                                        .read(settleRepositoryProvider)
                                        .setSimplify(widget.groupId, next),
                                  );
                                },
                              ),
                            ),
                          ],
                        ),
                        if (planCount > 0) ...<Widget>[
                          const SizedBox(height: TeiloSpacing.x5),
                          AnimatedSwitcher(
                            duration: motion.standard,
                            child: Align(
                              key: ValueKey<String>(planNote),
                              alignment: Alignment.centerLeft,
                              child: Text(
                                planNote.toUpperCase(),
                                key: const Key('settle-plan-note'),
                                style: TeiloTypography.labelMono.copyWith(
                                  color: TeiloColors.acid,
                                ),
                              ),
                            ),
                          ),
                          const SizedBox(height: TeiloSpacing.x3),
                          for (var index = 0; index < plan.length; index++)
                            _LaneEntrance(
                              key: ValueKey<String>(
                                'lane-entry-${balances.simplify}-$index-'
                                '${plan[index].from}-${plan[index].to}-'
                                '${plan[index].amountMinor}',
                              ),
                              index: index,
                              child: PaymentLane(
                                key: ValueKey<String>('payment-lane-$index'),
                                transfer: plan[index],
                                currency: balances.currency,
                                profiles: balances.profiles,
                                currentUserId: balances.currentUserId,
                                onTap: () =>
                                    unawaited(_openLane(plan[index], balances)),
                              ),
                            ),
                        ] else ...<Widget>[
                          const SizedBox(height: TeiloSpacing.x4),
                          Text(
                            l10n.settleAllSquareNote.toUpperCase(),
                            key: const Key('settle-all-square-note'),
                            style: TeiloTypography.labelMono.copyWith(
                              color: TeiloColors.acid,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: TeiloSpacing.x2),
                StaggeredEntrance(
                  4,
                  TeiloTextButton(
                    l10n.settleRecordPaymentEllipsis,
                    key: const Key('settle-record-custom'),
                    variant: TeiloTextButtonVariant.linkrow,
                    onTap: () => unawaited(_openCustom(balances)),
                  ),
                ),
                if (planCount > 0) ...<Widget>[
                  const SizedBox(height: TeiloSpacing.x5),
                  StaggeredEntrance(
                    5,
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            l10n.settleWhoStandsWhere.toUpperCase(),
                            style: TeiloTypography.labelMono.copyWith(
                              color: TeiloColors.paper,
                            ),
                          ),
                        ),
                        Text(
                          balances.currency.code.toUpperCase(),
                          style: TeiloTypography.labelMono.copyWith(
                            color: TeiloColors.faint,
                          ),
                        ),
                      ],
                    ),
                  ),
                  for (
                    var index = 0;
                    index < standRows.length;
                    index++
                  ) ...<Widget>[
                    const SizedBox(height: TeiloSpacing.x5),
                    StaggeredEntrance(
                      6 + index,
                      _StandCardForRow(
                        key: ValueKey<String>(
                          'stand-card-${standRows[index].userId}',
                        ),
                        row: standRows[index],
                        balances: balances,
                        plan: plan,
                        l10n: l10n,
                      ),
                    ),
                  ],
                ],
              ],
            ),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: _SettleDock(
              planCount: planCount,
              recording: _recordingAll,
              ctaLabel: planCount == 0
                  ? l10n.settleNothingToRecord
                  : l10n.settleRecordAllCta(planCount),
              onTap: planCount == 0 || _recordingAll
                  ? null
                  : () => _startRecordAll(balances),
            ),
          ),
          if (_recordingAll)
            Positioned.fill(
              child: RecordAllOverlay(
                count: _recordingCount,
                groupName: data.group.name,
              ),
            ),
        ],
      ),
    );
  }
}

/// Full-screen graphite overlay with acid check after recording all payments.
class RecordAllOverlay extends StatelessWidget {
  /// Creates the record-all overlay.
  const new({super.key, required this.count, required this.groupName});

  /// Number of recorded payments.
  final int count;

  /// Group display name.
  final String groupName;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return GestureDetector(
      key: const Key('record-all-overlay'),
      behavior: HitTestBehavior.opaque,
      child: ColoredBox(
        color: TeiloColors.graphite.withValues(
          alpha: TeiloAlphas.overlayStrong,
        ),
        child: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              RecordedCheck(
                key: const Key('record-all-check'),
                semanticLabel: l10n.settleRecordedTitle,
              ),
              const SizedBox(height: TeiloSpacing.x4),
              Text(
                l10n.settleRecordedTitle,
                style: TeiloTypography.confirmTitle,
              ),
              const SizedBox(height: TeiloSpacing.x3),
              Text(
                l10n.settleRecordedSummary(count, groupName),
                textAlign: TextAlign.center,
                style: TeiloTypography.labelMono,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _StandCardForRow extends StatelessWidget {
  const new({
    super.key,
    required this.row,
    required this.balances,
    required this.plan,
    required this.l10n,
  });

  final BalanceNetRow row;
  final BalancesData balances;
  final List<Transfer> plan;
  final AppLocalizations l10n;

  @override
  Widget build(BuildContext context) {
    final isSelf = row.userId == balances.currentUserId;
    final name = settleMemberName(
      userId: row.userId,
      currentUserId: balances.currentUserId,
      profiles: balances.profiles,
      l10n: l10n,
    );
    final head = row.netMinor > 0
        ? (isSelf ? l10n.settleYouGetBack : l10n.settleNameGetsBack(name))
        : (isSelf ? l10n.settleYouPay : l10n.settleNamePays(name));
    final lines = <StandWhereLine>[];
    if (row.netMinor > 0) {
      for (final transfer in plan) {
        if (transfer.to == row.userId) {
          lines.add(
            StandWhereLine(
              label: l10n.settleFromLine(
                settleMemberName(
                  userId: transfer.from,
                  currentUserId: balances.currentUserId,
                  profiles: balances.profiles,
                  l10n: l10n,
                  lower: true,
                ),
              ),
              amountMinor: transfer.amountMinor,
              fromUserId: transfer.from,
              toUserId: transfer.to,
            ),
          );
        }
      }
    } else {
      for (final transfer in plan) {
        if (transfer.from == row.userId) {
          lines.add(
            StandWhereLine(
              label: l10n.settleToLine(
                settleMemberName(
                  userId: transfer.to,
                  currentUserId: balances.currentUserId,
                  profiles: balances.profiles,
                  l10n: l10n,
                  lower: true,
                ),
              ),
              amountMinor: transfer.amountMinor,
              fromUserId: transfer.from,
              toUserId: transfer.to,
            ),
          );
        }
      }
    }
    return StandWhereCard(
      userId: row.userId,
      head: head,
      netMinor: row.netMinor,
      currency: balances.currency,
      profiles: balances.profiles,
      currentUserId: balances.currentUserId,
      lines: lines,
    );
  }
}

class _SettleDock extends StatelessWidget {
  const new({
    required this.planCount,
    required this.recording,
    required this.ctaLabel,
    required this.onTap,
  });

  final int planCount;
  final bool recording;
  final String ctaLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.paddingOf(context).bottom;
    final transparent = TeiloColors.graphite.withValues(
      alpha: TeiloAlphas.none,
    );
    final disabled = planCount == 0;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: <Color>[transparent, TeiloColors.graphite],
        ),
      ),
      child: Padding(
        padding: EdgeInsets.fromLTRB(
          TeiloSpacing.x9,
          TeiloSpacing.x5,
          TeiloSpacing.x9,
          bottomInset + TeiloSpacing.x7,
        ),
        child: TeiloCta(
          ctaLabel,
          key: const Key('settle-record-all'),
          state: disabled
              ? TeiloCtaState.disabled
              : recording
              ? TeiloCtaState.busy
              : TeiloCtaState.idle,
          onTap: onTap,
        ),
      ),
    );
  }
}

class _SettleTopBar extends StatelessWidget {
  const new({required this.title, required this.onBack});

  final String title;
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
          key: const Key('settle-back'),
          icon: backIcon,
          semanticLabel: l10n.back,
          onTap: onBack,
        ),
        Expanded(
          child: Center(
            child: Text(
              title,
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

class _SettleLoadingCard extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return TeiloTile(
      key: const Key('settle-loading'),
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

class _SettleErrorCard extends StatelessWidget {
  const new({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return TeiloTile(
      key: const Key('settle-error'),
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
                key: const Key('settle-retry'),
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

class _LaneEntrance extends StatefulWidget {
  const new({super.key, required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  State<_LaneEntrance> createState() => _LaneEntranceState();
}

class _LaneEntranceState extends State<_LaneEntrance>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Animation<double> _animation = const AlwaysStoppedAnimation<double>(0);
  bool _configured = false;
  bool _reduced = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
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
    final delay = motion.laneStagger * widget.index;
    final total = delay + motion.pop;
    final delayFraction = total.inMicroseconds == 0
        ? 0.0
        : delay.inMicroseconds / total.inMicroseconds;
    _controller.duration = total;
    _animation = _controller.drive(
      CurveTween(
        curve: Interval(
          delayFraction.clamp(0.0, 1.0),
          1,
          curve: motion.easeStandard,
        ),
      ),
    );
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_reduced) {
      return widget.child;
    }
    return FadeTransition(
      opacity: _animation,
      child: AnimatedBuilder(
        animation: _animation,
        child: widget.child,
        builder: (context, child) {
          final progress = _animation.value.clamp(0.0, 1.0);
          return Transform.translate(
            offset: Offset(-TeiloSpacing.x7 * (1 - progress), 0),
            child: child,
          );
        },
      ),
    );
  }
}
