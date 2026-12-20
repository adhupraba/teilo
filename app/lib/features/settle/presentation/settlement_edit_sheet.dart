import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/common/presentation/confirm_sheet.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';
import 'package:teilo/features/settle/data/settle_repository.dart';
import 'package:teilo/features/settle/presentation/custom_payment_sheet.dart';
import 'package:teilo/features/settle/presentation/widgets/settlement_row.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Full-height settlement detail/edit sheet opened from Payments (§5.11).
class SettlementEditSheet extends ConsumerStatefulWidget {
  /// Creates the settlement edit sheet for [settlement].
  const new({
    super.key,
    required this.groupId,
    required this.groupName,
    required this.currency,
    required this.memberIds,
    required this.profiles,
    required this.currentUserId,
    required this.settlement,
    required this.pending,
  });

  /// Owning group id.
  final String groupId;

  /// Group display name.
  final String groupName;

  /// Group currency metadata.
  final Currency currency;

  /// Active member ids in display order.
  final List<String> memberIds;

  /// Cached profiles.
  final Map<String, Profile> profiles;

  /// Signed-in viewer user id.
  final String currentUserId;

  /// Settlement row being edited.
  final Settlement settlement;

  /// Whether the row still has a pending outbox entry.
  final bool pending;

  @override
  ConsumerState<SettlementEditSheet> createState() =>
      _SettlementEditSheetState();
}

class _SettlementEditSheetState extends ConsumerState<SettlementEditSheet> {
  late final TextEditingController _amountController;
  late final TextEditingController _noteController;
  late String _fromUserId;
  late String _toUserId;
  late String _date;
  bool _busy = false;
  String? _submitError;

  @override
  void initState() {
    super.initState();
    final settlement = widget.settlement;
    _fromUserId = settlement.fromUserId;
    _toUserId = settlement.toUserId;
    _date = settlement.settlementDate;
    _amountController = TextEditingController(
      text: moneyInputFor(settlement.amountMinor, widget.currency),
    )..addListener(_onChanged);
    _noteController = TextEditingController(text: settlement.note ?? '')
      ..addListener(_onNoteChanged);
  }

  void _onChanged() {
    if (mounted) {
      setState(() {
        _submitError = null;
      });
    }
  }

  void _onNoteChanged() {
    final value = _noteController.value;
    if (value.text.runes.length <= 200) {
      if (mounted) {
        setState(() {});
      }
      return;
    }
    final truncated = String.fromCharCodes(value.text.runes.take(200));
    _noteController.value = value.copyWith(
      text: truncated,
      selection: TextSelection.collapsed(offset: truncated.length),
      composing: TextRange.empty,
    );
  }

  @override
  void dispose() {
    _amountController
      ..removeListener(_onChanged)
      ..dispose();
    _noteController
      ..removeListener(_onNoteChanged)
      ..dispose();
    super.dispose();
  }

  void _close() {
    if (_busy) {
      return;
    }
    final navigator = Navigator.maybeOf(context);
    if (navigator != null && navigator.canPop()) {
      navigator.pop();
    }
  }

  int? get _parsedMinor =>
      parsePaymentAmount(_amountController.text, widget.currency);

  bool get _valid => _parsedMinor != null && _fromUserId != _toUserId;

  void _cycleFrom() {
    final index = widget.memberIds.indexOf(_fromUserId);
    final next = widget.memberIds[(index + 1) % widget.memberIds.length];
    setState(() {
      _fromUserId = next;
      _submitError = null;
    });
  }

  void _cycleTo() {
    final index = widget.memberIds.indexOf(_toUserId);
    final next = widget.memberIds[(index + 1) % widget.memberIds.length];
    setState(() {
      _toUserId = next;
      _submitError = null;
    });
  }

  void _cycleDate() {
    final now = ref.read(groupsClockProvider).now();
    setState(() {
      _date = cyclePaymentDate(_date, now);
    });
  }

  String? _inlineError(AppLocalizations l10n) {
    if (_submitError != null) {
      return _submitError;
    }
    final text = _amountController.text.trim();
    if (text.isNotEmpty && _parsedMinor == null) {
      return l10n.recordPaymentErrorAmount;
    }
    if (_fromUserId == _toUserId) {
      return l10n.recordPaymentErrorSamePerson;
    }
    return null;
  }

  Future<void> _submit() async {
    if (_busy || !_valid) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    final minor = _parsedMinor;
    if (minor == null) {
      return;
    }
    setState(() {
      _busy = true;
      _submitError = null;
    });
    try {
      await ref
          .read(settleRepositoryProvider)
          .updateSettlement(
            id: widget.settlement.id,
            groupId: widget.groupId,
            fromUserId: _fromUserId,
            toUserId: _toUserId,
            amountMinor: minor,
            settlementDate: _date,
            note: _noteController.text,
            baseVersion: widget.settlement.serverVersion,
          );
      if (!mounted) {
        return;
      }
      ref.read(paymentFlashProvider.notifier).flash(<String>[
        widget.settlement.id,
      ]);
      setState(() {
        _busy = false;
      });
      _close();
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _submitError = l10n.errorUnknown;
      });
    }
  }

  Future<void> _askDelete() {
    return showConfirmSheet(
      context,
      kind: ConfirmKind.deleteSettlement,
      onConfirm: () {
        unawaited(_confirmDelete());
      },
    );
  }

  Future<void> _confirmDelete() async {
    if (!mounted) {
      return;
    }
    final l10n = AppLocalizations.of(context)!;
    setState(() {
      _busy = true;
      _submitError = null;
    });
    try {
      await ref
          .read(settleRepositoryProvider)
          .deleteSettlement(
            widget.settlement.id,
            widget.settlement.serverVersion,
          );
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
      });
      _close();
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _submitError = l10n.errorUnknown;
      });
    }
  }

  bool _isPending() {
    final rows = ref.watch(paymentsProvider(widget.groupId)).value;
    if (rows == null) {
      return widget.pending;
    }
    for (final row in rows) {
      if (row.settlement.id == widget.settlement.id) {
        return row.pending;
      }
    }
    return false;
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final pending = _isPending();
    final now = ref.watch(groupsClockProvider).now().toLocal();
    final minor = _parsedMinor;
    final preview = paymentPreviewAmount(minor ?? 0, widget.currency);
    final error = _inlineError(l10n);
    final valid = _valid && !_busy;
    return TeiloSheet(
      key: const Key('settlement-edit-sheet'),
      title: l10n.paymentsEditTitle,
      cancelLabel: l10n.cancel,
      meta: widget.currency.code,
      onCancel: _close,
      onDismiss: _close,
      dismissSemanticLabel: l10n.dismiss,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          const SizedBox(height: TeiloSpacing.x4),
          Text(
            l10n.paymentsEditLede(widget.groupName),
            style: TeiloTypography.bodyLede,
          ),
          if (pending) ...<Widget>[
            const SizedBox(height: TeiloSpacing.x4),
            Row(
              key: const Key('settlement-edit-pending'),
              children: <Widget>[
                const SettlementPendingDot(),
                const SizedBox(width: TeiloSpacing.x2),
                Expanded(
                  child: Text(
                    l10n.paymentsEditPending,
                    style: TeiloTypography.labelMonoSmall.copyWith(
                      color: TeiloColors.signal,
                    ),
                  ),
                ),
              ],
            ),
          ],
          const SizedBox(height: TeiloSpacing.x7),
          PaymentFlowRow(
            fromUserId: _fromUserId,
            toUserId: _toUserId,
            profiles: widget.profiles,
            currentUserId: widget.currentUserId,
            onTapFrom: _cycleFrom,
            onTapTo: _cycleTo,
          ),
          const SizedBox(height: TeiloSpacing.x7),
          TeiloField(
            key: const Key('edit-payment-amount'),
            l10n.recordPaymentAmountLabel(widget.currency.code),
            _amountController,
            placeholder: l10n.recordPaymentAmountPlaceholder,
            keyboardType: TextInputType.numberWithOptions(
              decimal: widget.currency.exponent > 0,
            ),
            helperText: l10n.recordPaymentPreview(preview),
          ),
          const SizedBox(height: TeiloSpacing.x6),
          PaymentDateTile(
            key: const Key('edit-payment-date'),
            label: l10n.recordPaymentDateLabel,
            value: paymentDateLabel(rawDate: _date, now: now, l10n: l10n),
            onTap: _cycleDate,
          ),
          const SizedBox(height: TeiloSpacing.x6),
          TeiloField(
            key: const Key('edit-payment-note'),
            l10n.recordNoteLabel,
            _noteController,
            placeholder: l10n.recordNotePlaceholder,
          ),
          if (error != null) ...<Widget>[
            const SizedBox(height: TeiloSpacing.x5),
            PaymentErrorNote(error, key: const Key('edit-payment-error')),
          ],
          const SizedBox(height: TeiloSpacing.x7),
          TeiloCta(
            l10n.saveChanges,
            key: const Key('edit-payment-submit'),
            state: _busy
                ? TeiloCtaState.busy
                : valid
                ? TeiloCtaState.idle
                : TeiloCtaState.disabled,
            onTap: valid ? _submit : null,
          ),
          const SizedBox(height: TeiloSpacing.x4),
          Center(
            child: TeiloTextButton(
              l10n.paymentsDeleteAction,
              key: const Key('edit-payment-delete'),
              variant: TeiloTextButtonVariant.danger,
              onTap: _busy ? null : _askDelete,
            ),
          ),
          const SizedBox(height: TeiloSpacing.x4),
          Text(
            l10n.recordPaymentNote(widget.groupName, widget.currency.code),
            textAlign: TextAlign.center,
            style: TeiloTypography.hintText,
          ),
        ],
      ),
    );
  }
}

/// Shows the settlement edit sheet for [settlement].
Future<void> showSettlementEditSheet(
  BuildContext context, {
  required String groupId,
  required String groupName,
  required Currency currency,
  required List<String> memberIds,
  required Map<String, Profile> profiles,
  required String currentUserId,
  required Settlement settlement,
  required bool pending,
}) {
  return showGeneralDialog<void>(
    context: context,
    barrierColor: TeiloColors.graphite.withValues(alpha: TeiloAlphas.none),
    transitionDuration: TeiloMotion.resolve(context).standard,
    pageBuilder: (dialogContext, animation, secondaryAnimation) {
      return Material(
        type: MaterialType.transparency,
        child: SettlementEditSheet(
          groupId: groupId,
          groupName: groupName,
          currency: currency,
          memberIds: memberIds,
          profiles: profiles,
          currentUserId: currentUserId,
          settlement: settlement,
          pending: pending,
        ),
      );
    },
  );
}
