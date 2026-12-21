import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/groups/data/group_detail_repository.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';
import 'package:teilo/features/groups/presentation/widgets/empty_group_state.dart';
import 'package:teilo/features/settle/data/settle_repository.dart';
import 'package:teilo/features/settle/presentation/settlement_edit_sheet.dart';
import 'package:teilo/features/settle/presentation/widgets/settlement_row.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Payments tab body listing recorded settlements newest first (§5.11).
class PaymentsTab extends ConsumerStatefulWidget {
  /// Creates the Payments tab for [groupId] from [data].
  const new({
    super.key,
    required this.groupId,
    required this.data,
    this.readOnly,
  });

  /// Owning group id.
  final String groupId;

  /// Group detail read model.
  final GroupDetailData data;

  /// Optional explicit read-only override for the left-group route.
  final bool? readOnly;

  @override
  ConsumerState<PaymentsTab> createState() => _PaymentsTabState();
}

class _PaymentsTabState extends ConsumerState<PaymentsTab> {
  final Set<String> _seenIds = <String>{};
  final Set<String> _newIds = <String>{};
  bool _seenInitialized = false;
  Timer? _pruneTimer;

  @override
  void dispose() {
    _pruneTimer?.cancel();
    super.dispose();
  }

  bool _syncSeen(List<PaymentRowData> rows, Set<String> flashIds) {
    var added = false;
    if (!_seenInitialized) {
      _seenInitialized = true;
      for (final row in rows) {
        _seenIds.add(row.settlement.id);
        if (flashIds.contains(row.settlement.id)) {
          added = _newIds.add(row.settlement.id) || added;
        }
      }
      return added;
    }
    for (final row in rows) {
      if (_seenIds.add(row.settlement.id)) {
        added = _newIds.add(row.settlement.id) || added;
      }
      if (flashIds.contains(row.settlement.id)) {
        added = _newIds.add(row.settlement.id) || added;
      }
    }
    return added;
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

  Future<void> _openEdit(PaymentRowData row) {
    final data = widget.data;
    return showSettlementEditSheet(
      context,
      groupId: widget.groupId,
      groupName: data.group.name,
      currency: data.currency,
      memberIds: data.members.map((member) => member.userId).toList(),
      profiles: data.profiles,
      currentUserId: data.currentUserId,
      settlement: row.settlement,
      pending: row.pending,
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final asyncPayments = ref.watch(paymentsProvider(widget.groupId));
    final rows = asyncPayments.value;
    final flashIds = ref.watch(paymentFlashProvider);
    if (rows == null) {
      return const SizedBox.shrink(key: Key('payments-tab'));
    }
    final addedFlash = _syncSeen(rows, flashIds);
    if (addedFlash || (_newIds.isNotEmpty && _pruneTimer == null)) {
      _schedulePrune();
    }
    if (flashIds.isNotEmpty) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (!mounted) {
          return;
        }
        if (ref.read(paymentFlashProvider).isNotEmpty) {
          ref.read(paymentFlashProvider.notifier).clear();
        }
      });
    }
    final now = ref.watch(groupsClockProvider).now().toLocal();
    final isReadOnly = widget.readOnly ?? widget.data.left;

    if (rows.isEmpty) {
      return Padding(
        key: const Key('payments-tab'),
        padding: const EdgeInsets.only(top: TeiloSpacing.x6),
        child: EmptyGroupState(
          key: const Key('payments-empty'),
          title: l10n.paymentsEmptyTitle,
          body: l10n.paymentsEmptyBody,
        ),
      );
    }

    return Padding(
      key: const Key('payments-tab'),
      padding: const EdgeInsets.only(top: TeiloSpacing.x6),
      child: TeiloTile(
        borderRadius: TeiloRadii.xl,
        child: ClipRRect(
          borderRadius: TeiloBorders.all(TeiloRadii.xl),
          child: Column(
            children: <Widget>[
              for (var index = 0; index < rows.length; index++) ...<Widget>[
                if (index > 0)
                  Container(
                    height: TeiloSizes.focusRing / TeiloSizes.focusRing,
                    color: TeiloColors.lineHairline,
                  ),
                SettlementRow(
                  key: ValueKey<String>(
                    'settlement-row-${rows[index].settlement.id}',
                  ),
                  row: rows[index],
                  currency: widget.data.currency,
                  profiles: widget.data.profiles,
                  currentUserId: widget.data.currentUserId,
                  now: now,
                  highlight: _newIds.contains(rows[index].settlement.id),
                  readOnly: isReadOnly,
                  onTap: isReadOnly
                      ? null
                      : () => unawaited(_openEdit(rows[index])),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}
