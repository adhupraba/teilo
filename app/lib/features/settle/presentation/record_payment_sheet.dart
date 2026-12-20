import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/ledger/debt_simplifier.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/money/money.dart';
import 'package:teilo/core/money/money_formatter.dart';
import 'package:teilo/core/time/operational_timings.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/draw_check.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/settle/data/settle_repository.dart';
import 'package:teilo/features/settle/presentation/custom_payment_sheet.dart';
import 'package:teilo/features/settle/presentation/widgets/settlement_row.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Acid success check that pops in with spring motion and draws its tick.
class RecordedCheck extends StatefulWidget {
  /// Creates a recorded check.
  const new({super.key, this.semanticLabel, this.size = DrawCheck.defaultSize});

  /// Optional semantics label for the check.
  final String? semanticLabel;

  /// Square extent of the check.
  final double size;

  @override
  State<RecordedCheck> createState() => _RecordedCheckState();
}

class _RecordedCheckState extends State<RecordedCheck>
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
    _controller
      ..duration = motion.pop
      ..forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final check = DrawCheck(
      size: widget.size,
      semanticLabel: widget.semanticLabel,
    );
    if (_reduced) {
      return check;
    }
    final motion = TeiloMotion.resolve(context);
    return ScaleTransition(
      scale: _controller.drive(
        Tween<double>(
          begin: TeiloComponentMetrics.pulseScale,
          end: 1,
        ).chain(CurveTween(curve: motion.springCurve)),
      ),
      child: check,
    );
  }
}

/// Compact sheet for recording one suggested payment lane (§5.16).
class RecordOnePaymentSheet extends ConsumerStatefulWidget {
  /// Creates the record-one payment sheet.
  const new({
    super.key,
    required this.groupId,
    required this.transfer,
    required this.simplify,
    required this.currency,
    required this.profiles,
    required this.currentUserId,
  });

  /// Owning group id.
  final String groupId;

  /// Suggested transfer to record.
  final Transfer transfer;

  /// Whether the group is in Simplified mode for hint copy.
  final bool simplify;

  /// Group currency metadata.
  final Currency currency;

  /// Cached profiles.
  final Map<String, Profile> profiles;

  /// Signed-in viewer user id.
  final String currentUserId;

  @override
  ConsumerState<RecordOnePaymentSheet> createState() =>
      _RecordOnePaymentSheetState();
}

class _RecordOnePaymentSheetState extends ConsumerState<RecordOnePaymentSheet> {
  bool _busy = false;
  bool _done = false;
  String? _error;
  String? _recordedId;
  Timer? _closeTimer;

  @override
  void dispose() {
    _closeTimer?.cancel();
    super.dispose();
  }

  void _close([String? result]) {
    _closeTimer?.cancel();
    final navigator = Navigator.maybeOf(context);
    if (navigator != null && navigator.canPop()) {
      navigator.pop(result);
    }
  }

  Future<void> _confirm() async {
    if (_busy || _done) {
      return;
    }
    setState(() {
      _busy = true;
      _error = null;
    });
    try {
      final id = await ref
          .read(settleRepositoryProvider)
          .recordOne(widget.groupId, widget.transfer);
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _done = true;
        _recordedId = id;
      });
      _closeTimer = Timer(OperationalTimings.settleRecordedSheetHold, () {
        if (mounted) {
          _close(_recordedId);
        }
      });
    } on Object {
      if (!mounted) {
        return;
      }
      setState(() {
        _busy = false;
        _error = AppLocalizations.of(context)!.errorUnknown;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final transfer = widget.transfer;
    final amount = MoneyFormatter.format(
      Money(minorUnits: transfer.amountMinor.abs(), currency: widget.currency),
      locale: 'en_US',
    );
    final fromName = settleMemberName(
      userId: transfer.from,
      currentUserId: widget.currentUserId,
      profiles: widget.profiles,
      l10n: l10n,
    );
    final toLower = settleMemberName(
      userId: transfer.to,
      currentUserId: widget.currentUserId,
      profiles: widget.profiles,
      l10n: l10n,
      lower: true,
    );

    return TeiloHSheet(
      key: const Key('record-one-sheet'),
      title: _done ? null : l10n.recordPaymentTitle,
      meta: _done ? null : widget.currency.code,
      onDismiss: () => _close(_done ? _recordedId : null),
      dismissSemanticLabel: l10n.dismiss,
      child: _done
          ? Column(
              key: const Key('record-one-done'),
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                RecordedCheck(
                  key: const Key('record-one-check'),
                  semanticLabel: l10n.settleRecordedTitle,
                ),
                const SizedBox(height: TeiloSpacing.x4),
                Text(
                  l10n.settleRecordedTitle,
                  style: TeiloTypography.confirmTitle,
                ),
                const SizedBox(height: TeiloSpacing.x3),
                Text(
                  l10n.settleRecordedOneLine(fromName, toLower, amount),
                  textAlign: TextAlign.center,
                  style: TeiloTypography.labelMono,
                ),
              ],
            )
          : Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                PaymentFlowRow(
                  fromUserId: transfer.from,
                  toUserId: transfer.to,
                  profiles: widget.profiles,
                  currentUserId: widget.currentUserId,
                ),
                const SizedBox(height: TeiloSpacing.x6),
                Center(
                  child: Text(
                    amount,
                    key: const Key('record-one-amount'),
                    style: TeiloTypography.amount,
                  ),
                ),
                const SizedBox(height: TeiloSpacing.x3),
                Text(
                  (widget.simplify
                          ? l10n.settleRecordOneHintSimplify
                          : l10n.settleRecordOneHintDirect)
                      .toUpperCase(),
                  textAlign: TextAlign.center,
                  style: TeiloTypography.labelMono.copyWith(
                    color: TeiloColors.acid,
                  ),
                ),
                const SizedBox(height: TeiloSpacing.x7),
                TeiloCta(
                  l10n.settleRecordOneCta(amount),
                  key: const Key('record-one-submit'),
                  state: _busy ? TeiloCtaState.busy : TeiloCtaState.idle,
                  onTap: _busy ? null : _confirm,
                ),
                if (_error != null) ...<Widget>[
                  const SizedBox(height: TeiloSpacing.x4),
                  PaymentErrorNote(_error!),
                ],
                const SizedBox(height: TeiloSpacing.x4),
                Text(
                  l10n.settleRecordOneNote,
                  textAlign: TextAlign.center,
                  style: TeiloTypography.labelMonoSmall.copyWith(
                    color: TeiloColors.faint,
                  ),
                ),
              ],
            ),
    );
  }
}

/// Shows the compact record-one payment sheet and returns the recorded id.
Future<String?> showRecordOnePaymentSheet(
  BuildContext context, {
  required String groupId,
  required Transfer transfer,
  required bool simplify,
  required Currency currency,
  required Map<String, Profile> profiles,
  required String currentUserId,
}) {
  return showGeneralDialog<String>(
    context: context,
    barrierColor: TeiloColors.graphite.withValues(alpha: TeiloAlphas.none),
    transitionDuration: TeiloMotion.resolve(context).standard,
    pageBuilder: (dialogContext, animation, secondaryAnimation) {
      return Material(
        type: MaterialType.transparency,
        child: RecordOnePaymentSheet(
          groupId: groupId,
          transfer: transfer,
          simplify: simplify,
          currency: currency,
          profiles: profiles,
          currentUserId: currentUserId,
        ),
      );
    },
  );
}
