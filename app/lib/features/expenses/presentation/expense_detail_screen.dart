import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:intl/intl.dart';
import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/money/money.dart';
import 'package:teilo/core/money/money_formatter.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/flash.dart';
import 'package:teilo/design/motion/stagger.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/common/presentation/confirm_sheet.dart';
import 'package:teilo/features/expenses/data/expenses_repository.dart';
import 'package:teilo/features/expenses/presentation/widgets/comments_section.dart';
import 'package:teilo/features/expenses/presentation/widgets/history_section.dart';
import 'package:teilo/features/expenses/presentation/widgets/split_breakdown.dart';
import 'package:teilo/features/groups/data/group_detail_repository.dart';
import 'package:teilo/features/groups/data/groups_repository.dart'
    show groupsClockProvider;
import 'package:teilo/features/groups/presentation/widgets/expense_row.dart'
    show
        expenseAmountFlightShuttleBuilder,
        expenseAmountHeroTag,
        expenseCategoryCode,
        expenseCategoryLabel;
import 'package:teilo/l10n/generated/app_localizations.dart'
    show AppLocalizations;

/// Expense detail pushed screen (§5.14).
class ExpenseDetailScreen extends ConsumerStatefulWidget {
  /// Creates the Expense detail screen for [groupId] and [expenseId].
  const new({
    super.key,
    required this.groupId,
    required this.expenseId,
    this.left = false,
  });

  /// Owning group id from the route path.
  final String groupId;

  /// Expense id from the route path.
  final String expenseId;

  /// Forces read-only left-group mode even if the membership is still active.
  final bool left;

  @override
  ConsumerState<ExpenseDetailScreen> createState() =>
      _ExpenseDetailScreenState();
}

class _ExpenseDetailScreenState extends ConsumerState<ExpenseDetailScreen> {
  bool _deleting = false;
  String? _deleteError;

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

  void _openEdit() {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      unawaited(
        router.push(TeiloRoutes.expenseEdit(widget.groupId, widget.expenseId)),
      );
    }
  }

  Future<void> _askDelete() {
    return showConfirmSheet(
      context,
      kind: ConfirmKind.deleteExpense,
      onConfirm: () {
        unawaited(_deleteExpense());
      },
    );
  }

  Future<void> _deleteExpense() async {
    if (_deleting) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final rows =
        ref.read(groupExpensesProvider(widget.groupId)).value ??
        const <GroupExpenseRowData>[];
    GroupExpenseRowData? row;
    for (final candidate in rows) {
      if (candidate.expense.id == widget.expenseId) {
        row = candidate;
        break;
      }
    }
    if (row == null) {
      return;
    }
    setState(() {
      _deleting = true;
      _deleteError = null;
    });
    try {
      await ref
          .read(expensesRepositoryProvider)
          .delete(row.expense.id, row.expense.serverVersion);
      if (!mounted) {
        return;
      }
      ref.read(expenseDeletedNoticeProvider.notifier).show(widget.groupId);
      final router = GoRouter.maybeOf(context);
      if (router != null) {
        if (router.canPop()) {
          router.pop();
        } else {
          router.go(TeiloRoutes.group(widget.groupId));
        }
      } else {
        Navigator.maybePop(context);
      }
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() {
        _deleting = false;
        _deleteError = l10n.errorUnknown;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final now = ref.watch(groupsClockProvider).now();
    final state = ref.watch(groupDetailProvider(widget.groupId));
    final data = state.data;
    final padding = MediaQuery.paddingOf(context);
    final isIos = Theme.of(context).platform == TargetPlatform.iOS;
    final desiredTop = isIos
        ? TeiloSizes.safeContentTopIos
        : TeiloSizes.safeContentTopAndroid;
    final top = math.max(0, desiredTop - padding.top) + padding.top;
    final leftInset = math.max(TeiloSpacing.screenHorizontal, padding.left);
    final rightInset = math.max(TeiloSpacing.screenHorizontal, padding.right);
    final bottom = padding.bottom + TeiloSpacing.x16;

    if (data == null) {
      return Scaffold(
        key: const Key('expense-detail-screen'),
        backgroundColor: TeiloColors.graphite,
        body: SingleChildScrollView(
          key: const Key('expense-detail-scroll'),
          padding: EdgeInsets.fromLTRB(leftInset, top, rightInset, bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _TopBar(
                title: widget.left
                    ? l10n.groupTopbarLeft
                    : l10n.expenseDetailTitle,
                left: widget.left,
                onBack: _goBack,
              ),
              const SizedBox(height: TeiloSpacing.x8),
              if (state.isError)
                _NotFoundCard(onBack: _goBack)
              else
                const _LoadingCard(),
            ],
          ),
        ),
      );
    }

    final asyncRows = ref.watch(groupExpensesProvider(widget.groupId));
    final rows = asyncRows.value;
    GroupExpenseRowData? row;
    if (rows != null) {
      for (final candidate in rows) {
        if (candidate.expense.id == widget.expenseId) {
          row = candidate;
          break;
        }
      }
    }
    final readOnly = data.left || widget.left;
    if (rows == null || row == null) {
      return Scaffold(
        key: const Key('expense-detail-screen'),
        backgroundColor: TeiloColors.graphite,
        body: SingleChildScrollView(
          key: const Key('expense-detail-scroll'),
          padding: EdgeInsets.fromLTRB(leftInset, top, rightInset, bottom),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              _TopBar(
                title: readOnly
                    ? l10n.groupTopbarLeft
                    : l10n.expenseDetailTopbarTitle(data.group.name),
                left: readOnly,
                onBack: _goBack,
              ),
              const SizedBox(height: TeiloSpacing.x8),
              if (rows == null)
                const _LoadingCard()
              else
                _NotFoundCard(onBack: _goBack),
            ],
          ),
        ),
      );
    }

    final resolvedRow = row;
    final expense = resolvedRow.expense;
    final flashIds = ref.watch(expenseFlashProvider);
    final highlight = flashIds.contains(widget.expenseId);
    final routeCurrent = ModalRoute.of(context)?.isCurrent ?? true;
    if (highlight && routeCurrent) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        if (ref.read(expenseFlashProvider).contains(widget.expenseId)) {
          ref.read(expenseFlashProvider.notifier).clear();
        }
      });
    }
    final note = expense.notes?.trim();
    final hasNote = note != null && note.isNotEmpty;
    final memberIds = data.members
        .where((member) => member.leftAt == null)
        .map((member) => member.userId)
        .toList();

    return Scaffold(
      key: const Key('expense-detail-screen'),
      backgroundColor: TeiloColors.graphite,
      body: SingleChildScrollView(
        key: const Key('expense-detail-scroll'),
        padding: EdgeInsets.fromLTRB(leftInset, top, rightInset, bottom),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            StaggeredEntrance(
              0,
              _TopBar(
                title: l10n.expenseDetailTopbarTitle(data.group.name),
                left: readOnly,
                onBack: _goBack,
                onEdit: readOnly ? null : _openEdit,
              ),
            ),
            const SizedBox(height: TeiloSpacing.x6),
            StaggeredEntrance(
              1,
              _HeroCard(
                row: resolvedRow,
                currency: data.currency,
                profiles: data.profiles,
                currentUserId: data.currentUserId,
                left: readOnly,
                highlight: highlight,
                now: now,
              ),
            ),
            const SizedBox(height: TeiloSpacing.x5),
            StaggeredEntrance(
              2,
              SplitBreakdown(
                row: resolvedRow,
                currency: data.currency,
                profiles: data.profiles,
                currentUserId: data.currentUserId,
                memberIds: memberIds,
              ),
            ),
            if (hasNote) ...<Widget>[
              const SizedBox(height: TeiloSpacing.x5),
              StaggeredEntrance(3, _NoteCard(note: note)),
            ],
            const SizedBox(height: TeiloSpacing.x5),
            StaggeredEntrance(
              4,
              CommentsSection(
                expenseId: widget.expenseId,
                profiles: data.profiles,
                currentUserId: data.currentUserId,
                readOnly: readOnly,
              ),
            ),
            const SizedBox(height: TeiloSpacing.x5),
            StaggeredEntrance(
              5,
              HistorySection(
                expenseId: widget.expenseId,
                row: resolvedRow,
                profiles: data.profiles,
                currentUserId: data.currentUserId,
                readOnly: readOnly,
                onDelete: () {
                  if (!_deleting) {
                    unawaited(_askDelete());
                  }
                },
              ),
            ),
            if (_deleteError != null) ...<Widget>[
              const SizedBox(height: TeiloSpacing.x4),
              Text(
                _deleteError!,
                key: const Key('expense-detail-delete-error'),
                style: TeiloTypography.labelMonoSmall.copyWith(
                  color: TeiloColors.rose,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _TopBar extends StatelessWidget {
  const new({
    required this.title,
    required this.onBack,
    this.left = false,
    this.onEdit,
  });

  final String title;
  final VoidCallback onBack;
  final bool left;
  final VoidCallback? onEdit;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final isIos = Theme.of(context).platform == TargetPlatform.iOS;
    final backIcon = isIos ? LucideIcons.chevronLeft : LucideIcons.arrowLeft;
    final actions = left
        ? const _ReadOnlyLockKey()
        : onEdit != null
        ? TeiloKey(
            l10n.expenseEditAction,
            key: const Key('expense-detail-edit'),
            onTap: onEdit,
          )
        : const SizedBox(width: TeiloSizes.minTouchTarget);
    return Row(
      children: <Widget>[
        TeiloKey(
          '',
          key: const Key('expense-detail-back'),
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
      key: const Key('expense-detail-readonly-lock'),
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

class _HeroCard extends StatelessWidget {
  const new({
    required this.row,
    required this.currency,
    required this.profiles,
    required this.currentUserId,
    required this.left,
    required this.highlight,
    required this.now,
  });

  final GroupExpenseRowData row;
  final Currency currency;
  final Map<String, Profile> profiles;
  final String currentUserId;
  final bool left;
  final bool highlight;
  final DateTime now;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final expense = row.expense;
    final categoryLabel = expenseCategoryLabel(l10n, expense.category);
    final dateLabel = _expenseDateLabel(l10n, expense.expenseDate, now);
    final amount = _formatMoney(expense.amountMinor, currency);
    final payerNames = row.payerIds.isEmpty
        ? l10n.groupsUnknownMember
        : row.payerIds
              .map(
                (id) => resolveMemberName(
                  userId: id,
                  currentUserId: currentUserId,
                  profiles: profiles,
                  l10n: l10n,
                  lower: true,
                ),
              )
              .join(' & ');
    final paidBy = l10n.expenseDetailPaidBy(payerNames);
    final syncLabel = left
        ? l10n.groupReadOnlyKicker
        : row.pending
        ? l10n.expenseDetailSavedSyncing
        : l10n.syncSynced;
    return FlashOnChange(
      trigger:
          '${expense.updatedAt.microsecondsSinceEpoch}:'
          '${expense.serverVersion}:${row.pending}',
      highlight: highlight,
      borderRadius: TeiloBorders.all(TeiloRadii.xxl),
      child: ClipRRect(
        key: const Key('expense-detail-hero'),
        borderRadius: TeiloBorders.all(TeiloRadii.xxl),
        child: DecoratedBox(
          decoration: const BoxDecoration(color: TeiloColors.signal),
          child: Stack(
            children: <Widget>[
              Positioned(
                right: TeiloSizes.expenseHeroRingOffsetRight,
                top: TeiloSizes.expenseHeroRingOffsetTop,
                child: IgnorePointer(
                  child: Container(
                    width: TeiloSizes.expenseHeroRingSize,
                    height: TeiloSizes.expenseHeroRingSize,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      border: Border.all(
                        color: TeiloColors.ink.withValues(
                          alpha: TeiloAlphas.heroRing,
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  TeiloSpacing.x9,
                  TeiloSpacing.x9,
                  TeiloSpacing.x9,
                  TeiloSpacing.x8,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Container(
                          width: TeiloSizes.expenseHeroDotSize,
                          height: TeiloSizes.expenseHeroDotSize,
                          decoration: const BoxDecoration(
                            shape: BoxShape.circle,
                            color: TeiloColors.ink,
                          ),
                        ),
                        const SizedBox(width: TeiloSpacing.x3),
                        Expanded(
                          child: Text(
                            '${categoryLabel.toUpperCase()} · '
                            '${dateLabel.toUpperCase()}',
                            key: const Key('expense-detail-tag'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TeiloTypography.labelMono.copyWith(
                              color: TeiloColors.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: TeiloSpacing.x4),
                        Container(
                          width: TeiloSizes.categoryTile,
                          height: TeiloSizes.categoryTile,
                          alignment: Alignment.center,
                          decoration: BoxDecoration(
                            color: TeiloColors.ink.withValues(
                              alpha: TeiloAlphas.inkTint,
                            ),
                            borderRadius: TeiloBorders.all(TeiloRadii.md),
                            border: Border.all(
                              color: TeiloColors.ink.withValues(
                                alpha: TeiloAlphas.inkBorder,
                              ),
                            ),
                          ),
                          child: Text(
                            expenseCategoryCode(expense.category),
                            style: TeiloTypography.categoryTileCode.copyWith(
                              color: TeiloColors.ink,
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: TeiloSpacing.x5),
                    Text(
                      expense.description,
                      key: const Key('expense-detail-title'),
                      style: TeiloTypography.titleExpense,
                    ),
                    const SizedBox(height: TeiloSpacing.x4),
                    FittedBox(
                      fit: BoxFit.scaleDown,
                      alignment: Alignment.centerLeft,
                      child: Semantics(
                        label: l10n.expenseAmountAria(amount),
                        excludeSemantics: true,
                        child: Hero(
                          tag: expenseAmountHeroTag(expense.id),
                          flightShuttleBuilder:
                              expenseAmountFlightShuttleBuilder,
                          child: Material(
                            type: MaterialType.transparency,
                            child: Text(
                              amount,
                              key: const Key('expense-detail-amount'),
                              maxLines: 1,
                              style: TeiloTypography.expenseDetailAmount,
                            ),
                          ),
                        ),
                      ),
                    ),
                    const SizedBox(height: TeiloSpacing.x4),
                    Container(
                      height: TeiloSizes.focusRing / TeiloSizes.focusRing,
                      color: TeiloColors.ink.withValues(
                        alpha: TeiloAlphas.heroDivider,
                      ),
                    ),
                    const SizedBox(height: TeiloSpacing.x5),
                    Row(
                      children: <Widget>[
                        Expanded(
                          child: Text(
                            paidBy.toUpperCase(),
                            key: const Key('expense-detail-paid-by'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TeiloTypography.labelMono.copyWith(
                              color: TeiloColors.ink,
                            ),
                          ),
                        ),
                        const SizedBox(width: TeiloSpacing.x4),
                        Text(
                          syncLabel.toUpperCase(),
                          key: const Key('expense-detail-sync'),
                          maxLines: 1,
                          style: TeiloTypography.labelMonoSmall.copyWith(
                            color: TeiloColors.ink,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _NoteCard extends StatelessWidget {
  const new({required this.note});

  final String note;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return TeiloTile(
      key: const Key('expense-detail-note-card'),
      borderRadius: TeiloRadii.xl,
      padding: const EdgeInsets.fromLTRB(
        TeiloSpacing.x8,
        TeiloSpacing.x7,
        TeiloSpacing.x8,
        TeiloSpacing.x7,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(
            l10n.expenseDetailNoteTitle.toUpperCase(),
            style: TeiloTypography.labelMono.copyWith(color: TeiloColors.paper),
          ),
          const SizedBox(height: TeiloSpacing.x3),
          Text(
            note,
            key: const Key('expense-detail-note'),
            style: TeiloTypography.expenseNoteBody,
          ),
        ],
      ),
    );
  }
}

class _LoadingCard extends StatelessWidget {
  const new();

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return TeiloTile(
      key: const Key('expense-detail-loading'),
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

class _NotFoundCard extends StatelessWidget {
  const new({required this.onBack});

  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return TeiloTile(
      key: const Key('expense-not-found'),
      padding: const EdgeInsets.all(TeiloSpacing.x8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Text(l10n.expenseNotFound, style: TeiloTypography.body),
          const SizedBox(height: TeiloSpacing.x5),
          Align(
            alignment: Alignment.centerLeft,
            child: IntrinsicWidth(
              child: TeiloKey(
                l10n.back,
                key: const Key('expense-not-found-back'),
                variant: TeiloKeyVariant.signal,
                onTap: onBack,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _formatMoney(int minorUnits, Currency currency) {
  return MoneyFormatter.format(
    Money(minorUnits: minorUnits, currency: currency),
    locale: 'en_US',
  );
}

String _expenseDateLabel(AppLocalizations l10n, String rawDate, DateTime now) {
  final parsed = DateTime.tryParse(rawDate);
  if (parsed == null) {
    return rawDate;
  }
  final localNow = now.toLocal();
  final today = DateTime(localNow.year, localNow.month, localNow.day);
  final date = DateTime(parsed.year, parsed.month, parsed.day);
  final diff = today.difference(date).inDays;
  if (diff == 0) {
    return l10n.dateToday;
  }
  if (diff == 1) {
    return l10n.dateYesterday;
  }
  return DateFormat('d MMM', 'en_US').format(date);
}
