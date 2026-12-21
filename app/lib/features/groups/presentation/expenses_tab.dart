import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/expenses/data/expenses_repository.dart'
    show expenseFlashProvider;
import 'package:teilo/features/groups/data/group_detail_repository.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';
import 'package:teilo/features/groups/presentation/share_invite_sheet.dart';
import 'package:teilo/features/groups/presentation/widgets/empty_group_state.dart';
import 'package:teilo/features/groups/presentation/widgets/expense_row.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Expenses tab body with search, day sections, rows and empty state.
class ExpensesTab extends ConsumerStatefulWidget {
  /// Creates the Expenses tab for [groupId] from [data].
  const new({
    super.key,
    required this.groupId,
    required this.data,
    this.expensesOverride,
    this.onInviteCopied,
    this.readOnly,
  });

  /// Owning group id.
  final String groupId;

  /// Group detail read model.
  final GroupDetailData data;

  /// Optional explicit read-only override for the left-group route.
  final bool? readOnly;

  /// Optional preset rows used by goldens and focused tests.
  final List<GroupExpenseRowData>? expensesOverride;

  /// Called when the share sheet copied state changes.
  final ValueChanged<bool>? onInviteCopied;

  @override
  ConsumerState<ExpensesTab> createState() => _ExpensesTabState();
}

class _ExpensesTabState extends ConsumerState<ExpensesTab> {
  final TextEditingController _searchController = TextEditingController();
  final Set<String> _seenIds = <String>{};
  final Set<String> _newIds = <String>{};
  String _query = '';
  bool _seenInitialized = false;
  bool _copied = false;
  Timer? _pruneTimer;

  @override
  void dispose() {
    _pruneTimer?.cancel();
    _searchController.dispose();
    super.dispose();
  }

  void _syncSeen(List<GroupExpenseRowData> rows, Set<String> flashIds) {
    if (!_seenInitialized) {
      _seenInitialized = true;
      for (final row in rows) {
        _seenIds.add(row.expense.id);
        if (flashIds.contains(row.expense.id)) {
          _newIds.add(row.expense.id);
        }
      }
      return;
    }
    for (final row in rows) {
      if (_seenIds.add(row.expense.id) || flashIds.contains(row.expense.id)) {
        _newIds.add(row.expense.id);
      }
    }
  }

  void _schedulePrune() {
    if (_newIds.isEmpty || (_pruneTimer?.isActive ?? false)) {
      return;
    }
    final duration = TeiloMotion.resolve(context).flash;
    _pruneTimer = Timer(duration, () {
      _pruneTimer = null;
      if (mounted && _newIds.isNotEmpty) {
        setState(_newIds.clear);
      }
    });
  }

  void _openExpense(String expenseId) {
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      final readOnly = widget.readOnly ?? widget.data.left;
      unawaited(
        router.push(
          TeiloRoutes.expense(widget.groupId, expenseId, left: readOnly),
        ),
      );
    }
  }

  Future<void> _openShareSheet() async {
    final data = widget.data;
    await showShareInviteSheet(
      context,
      groupId: widget.groupId,
      groupName: data.group.name,
      icon: data.group.icon,
      color: data.group.color,
      onCopiedChanged: (copied) {
        if (mounted) {
          setState(() {
            _copied = _copied || copied;
          });
        }
        widget.onInviteCopied?.call(copied);
      },
    );
    if (mounted && _copied) {
      setState(() {
        _copied = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final asyncRows = ref.watch(groupExpensesProvider(widget.groupId));
    final rows = widget.expensesOverride ?? asyncRows.value;
    final flashIds = ref.watch(expenseFlashProvider);
    if (rows == null) {
      return const SizedBox.shrink();
    }
    final routeCurrent = ModalRoute.of(context)?.isCurrent ?? true;
    final activeFlash = routeCurrent ? flashIds : const <String>{};
    _syncSeen(rows, activeFlash);
    if (_newIds.isNotEmpty) {
      _schedulePrune();
    }
    if (activeFlash.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        if (ref.read(expenseFlashProvider).isNotEmpty) {
          ref.read(expenseFlashProvider.notifier).clear();
        }
      });
    }
    final now = ref.watch(groupsClockProvider).now().toLocal();
    final filtered = filterExpenseRows(rows, _query);
    final sections = groupExpenseRowsByLocalDay(filtered, now);
    final trimmedQuery = _query.trim();
    final hasAny = rows.isNotEmpty;
    final isReadOnly = widget.readOnly ?? widget.data.left;

    return Column(
      key: const Key('expenses-tab'),
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (hasAny) ...<Widget>[
          Padding(
            padding: const EdgeInsets.only(top: TeiloSpacing.x6),
            child: TeiloSearch(
              _searchController,
              key: const Key('expenses-search'),
              placeholder: l10n.expensesSearchPlaceholder(
                widget.data.group.name,
              ),
              clearSemanticLabel: l10n.clearSearch,
              onChanged: (value) {
                setState(() {
                  _query = value;
                });
              },
            ),
          ),
          if (sections.isEmpty && trimmedQuery.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: TeiloSpacing.x2,
                vertical: TeiloSpacing.x11,
              ),
              child: Center(
                child: Text(
                  l10n.expensesNoMatches(trimmedQuery),
                  key: const Key('expenses-no-hits'),
                  textAlign: TextAlign.center,
                  style: TeiloTypography.bodySmall.copyWith(
                    color: TeiloColors.muted,
                  ),
                ),
              ),
            )
          else
            for (final section in sections)
              _DaySection(
                key: ValueKey<String>('day-${section.date.toIso8601String()}'),
                section: section,
                data: widget.data,
                newIds: _newIds,
                onTapExpense: _openExpense,
              ),
        ] else
          Padding(
            padding: const EdgeInsets.only(top: TeiloSpacing.x6),
            child: EmptyGroupState(
              key: const Key('expenses-empty'),
              title: l10n.expensesEmptyTitle,
              body: l10n.expensesEmptyBody,
              actionLabel: isReadOnly
                  ? null
                  : _copied
                  ? l10n.expensesInviteCopied
                  : l10n.expensesShareInviteLink,
              actionKey: const Key('expenses-share-invite'),
              onAction: isReadOnly ? null : _openShareSheet,
            ),
          ),
      ],
    );
  }
}

class _DaySection extends StatelessWidget {
  const new({
    super.key,
    required this.section,
    required this.data,
    required this.newIds,
    required this.onTapExpense,
  });

  final ExpenseDaySection section;
  final GroupDetailData data;
  final Set<String> newIds;
  final ValueChanged<String> onTapExpense;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Padding(
          padding: const EdgeInsets.fromLTRB(
            TeiloSpacing.x1,
            TeiloSpacing.x11,
            TeiloSpacing.x1,
            TeiloSpacing.x5,
          ),
          child: Row(
            children: <Widget>[
              Semantics(
                header: true,
                child: Text(
                  section.label.toUpperCase(),
                  style: TeiloTypography.labelMono.copyWith(
                    color: TeiloColors.paper,
                  ),
                ),
              ),
              const SizedBox(width: TeiloSpacing.x5),
              Expanded(
                child: Container(
                  height: TeiloSizes.focusRing / TeiloSizes.focusRing,
                  color: TeiloColors.lineHairline,
                ),
              ),
            ],
          ),
        ),
        TeiloTile(
          borderRadius: TeiloRadii.xl,
          child: ClipRRect(
            borderRadius: TeiloBorders.all(TeiloRadii.xl),
            child: Column(
              children: <Widget>[
                for (
                  var index = 0;
                  index < section.rows.length;
                  index++
                ) ...<Widget>[
                  if (index > 0)
                    Container(
                      height: TeiloSizes.focusRing / TeiloSizes.focusRing,
                      color: TeiloColors.lineHairline,
                    ),
                  ExpenseRow(
                    key: ValueKey<String>(
                      'expense-row-${section.rows[index].expense.id}',
                    ),
                    row: section.rows[index],
                    currency: data.currency,
                    profiles: data.profiles,
                    currentUserId: data.currentUserId,
                    highlight: newIds.contains(section.rows[index].expense.id),
                    onTap: () => onTapExpense(section.rows[index].expense.id),
                  ),
                ],
              ],
            ),
          ),
        ),
      ],
    );
  }
}
