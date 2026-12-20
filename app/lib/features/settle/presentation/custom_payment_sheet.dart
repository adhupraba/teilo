import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/ledger/debt_simplifier.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/money/money.dart';
import 'package:teilo/core/money/money_formatter.dart';
import 'package:teilo/core/money/money_parser.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/groups/data/groups_repository.dart';
import 'package:teilo/features/settle/data/settle_repository.dart';
import 'package:teilo/features/settle/presentation/widgets/payment_lane.dart';
import 'package:teilo/features/settle/presentation/widgets/settlement_row.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Parses [text] into minor units, returning null when invalid or zero.
int? parsePaymentAmount(String text, Currency currency) {
  try {
    return MoneyParser.parse(text, currency, locale: 'en_US').minorUnits;
  } on MoneyParseException {
    return null;
  }
}

/// Formats [minorUnits] as an unsigned money string for previews.
String paymentPreviewAmount(int minorUnits, Currency currency) {
  return MoneyFormatter.format(
    Money(minorUnits: minorUnits, currency: currency),
    locale: 'en_US',
  );
}

/// Local next date when cycling Today/Yesterday.
String cyclePaymentDate(String current, DateTime now) {
  final today = formatLocalDate(now);
  final yesterday = formatLocalDate(
    DateTime(now.toLocal().year, now.toLocal().month, now.toLocal().day - 1),
  );
  if (current == today) {
    return yesterday;
  }
  return today;
}

/// Display label for a paying party in a sheet flow row.
String paymentFromLabel({
  required String userId,
  required String currentUserId,
  required Map<String, Profile> profiles,
  required AppLocalizations l10n,
}) {
  if (userId == currentUserId) {
    return l10n.recordPaymentYouPay;
  }
  return l10n.recordPaymentFromPays(
    settleMemberName(
      userId: userId,
      currentUserId: currentUserId,
      profiles: profiles,
      l10n: l10n,
    ),
  );
}

/// Display label for a receiving party in a sheet flow row.
String paymentToLabel({
  required String userId,
  required String currentUserId,
  required Map<String, Profile> profiles,
  required AppLocalizations l10n,
}) {
  return settleMemberName(
    userId: userId,
    currentUserId: currentUserId,
    profiles: profiles,
    l10n: l10n,
  );
}

/// Tappable from → to flow row shared by payment sheets.
class PaymentFlowRow extends StatelessWidget {
  /// Creates a payment flow row.
  const new({
    super.key,
    required this.fromUserId,
    required this.toUserId,
    required this.profiles,
    required this.currentUserId,
    this.onTapFrom,
    this.onTapTo,
  });

  /// Sender user id.
  final String fromUserId;

  /// Recipient user id.
  final String toUserId;

  /// Cached profiles.
  final Map<String, Profile> profiles;

  /// Signed-in viewer user id.
  final String currentUserId;

  /// Optional cycle callback for the sender.
  final VoidCallback? onTapFrom;

  /// Optional cycle callback for the recipient.
  final VoidCallback? onTapTo;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final fromLabel = paymentFromLabel(
      userId: fromUserId,
      currentUserId: currentUserId,
      profiles: profiles,
      l10n: l10n,
    );
    final toLabel = paymentToLabel(
      userId: toUserId,
      currentUserId: currentUserId,
      profiles: profiles,
      l10n: l10n,
    );
    return Row(
      children: <Widget>[
        Flexible(
          child: _PartyButton(
            key: const Key('payment-flow-from'),
            userId: fromUserId,
            label: fromLabel,
            profiles: profiles,
            currentUserId: currentUserId,
            onTap: onTapFrom,
          ),
        ),
        const SizedBox(width: TeiloSpacing.x6),
        const Expanded(child: PaymentTrack(dotSize: TeiloSizes.laneDotCompact)),
        const SizedBox(width: TeiloSpacing.x6),
        Flexible(
          child: _PartyButton(
            key: const Key('payment-flow-to'),
            userId: toUserId,
            label: toLabel,
            profiles: profiles,
            currentUserId: currentUserId,
            onTap: onTapTo,
          ),
        ),
      ],
    );
  }
}

class _PartyButton extends StatelessWidget {
  const new({
    super.key,
    required this.userId,
    required this.label,
    required this.profiles,
    required this.currentUserId,
    this.onTap,
  });

  final String userId;
  final String label;
  final Map<String, Profile> profiles;
  final String currentUserId;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final content = Column(
      mainAxisSize: MainAxisSize.min,
      children: <Widget>[
        SettlementPartyAvatar(
          userId: userId,
          profiles: profiles,
          currentUserId: currentUserId,
          size: TeiloSizes.avatarLarge,
        ),
        const SizedBox(height: TeiloSpacing.x3),
        Text(
          label.toUpperCase(),
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          textAlign: TextAlign.center,
          style: TeiloTypography.labelMono.copyWith(color: TeiloColors.paper),
        ),
      ],
    );
    if (onTap == null) {
      return content;
    }
    return TeiloInteractive(
      onTap: onTap,
      semanticLabel: label,
      borderRadius: TeiloBorders.all(TeiloRadii.lg),
      pressedScale: TeiloComponentMetrics.pressedScaleSegmented,
      minWidth: TeiloSizes.minTouchTarget,
      minHeight: TeiloSizes.minTouchTarget,
      child: content,
    );
  }
}

/// Tappable date field tile matching [TeiloField] chrome.
class PaymentDateTile extends StatelessWidget {
  /// Creates a payment date tile.
  const new({
    super.key,
    required this.label,
    required this.value,
    required this.onTap,
  });

  /// Mono label above the value.
  final String label;

  /// Display date label such as `Today` or `Yesterday`.
  final String value;

  /// Called when the tile is tapped.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return TeiloInteractive(
      onTap: onTap,
      semanticLabel: l10n.recordPaymentDateAria(label, value),
      borderRadius: TeiloBorders.all(TeiloRadii.key),
      pressedScale: TeiloComponentMetrics.pressedScaleTile,
      child: Container(
        padding: const EdgeInsets.fromLTRB(
          TeiloSpacing.x7,
          TeiloSpacing.x5,
          TeiloSpacing.x7,
          TeiloSpacing.x6,
        ),
        decoration: BoxDecoration(
          color: TeiloColors.panel,
          borderRadius: TeiloBorders.all(TeiloRadii.key),
          border: Border.all(color: TeiloColors.lineHairline),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(label.toUpperCase(), style: TeiloTypography.labelMono),
            const SizedBox(height: TeiloSpacing.x1),
            Text(value, style: TeiloTypography.fieldValue),
          ],
        ),
      ),
    );
  }
}

/// Inline rose validation error note on payment sheets.
class PaymentErrorNote extends StatelessWidget {
  /// Creates an inline error note for [message].
  const new(this.message, {super.key});

  /// Error copy.
  final String message;

  @override
  Widget build(BuildContext context) {
    return Text(
      message,
      style: TeiloTypography.labelMonoSmall.copyWith(color: TeiloColors.rose),
    );
  }
}

/// Full-height custom payment sheet (`ui-spec.md` §5.17).
class CustomPaymentSheet extends ConsumerStatefulWidget {
  /// Creates the custom payment sheet.
  const new({
    super.key,
    required this.groupId,
    required this.groupName,
    required this.currency,
    required this.memberIds,
    required this.profiles,
    required this.currentUserId,
    this.initialTransfer,
  });

  /// Group identifier.
  final String groupId;

  /// Group display name.
  final String groupName;

  /// Group currency metadata.
  final Currency currency;

  /// Active member user ids in display order.
  final List<String> memberIds;

  /// Cached profiles.
  final Map<String, Profile> profiles;

  /// Signed-in viewer user id.
  final String currentUserId;

  /// Optional suggested lane used to prefill from, to and amount.
  final Transfer? initialTransfer;

  @override
  ConsumerState<CustomPaymentSheet> createState() => _CustomPaymentSheetState();
}

class _CustomPaymentSheetState extends ConsumerState<CustomPaymentSheet> {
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
    final other = widget.memberIds.firstWhere(
      (id) => id != widget.currentUserId,
      orElse: () => widget.currentUserId,
    );
    final suggested = widget.initialTransfer;
    _fromUserId = _inMembers(suggested?.from)
        ? suggested!.from
        : widget.currentUserId;
    _toUserId = _inMembers(suggested?.to) ? suggested!.to : other;
    _date = todayLocalDate(ref.read(groupsClockProvider));
    _amountController = TextEditingController(
      text: suggested == null
          ? ''
          : moneyInputFor(suggested.amountMinor, widget.currency),
    )..addListener(_onChanged);
    _noteController = TextEditingController()..addListener(_onNoteChanged);
  }

  bool _inMembers(String? id) {
    return id != null && widget.memberIds.contains(id);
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
      final id = await ref
          .read(settleRepositoryProvider)
          .recordCustom(
            groupId: widget.groupId,
            fromUserId: _fromUserId,
            toUserId: _toUserId,
            amountMinor: minor,
            settlementDate: _date,
            note: _noteController.text,
          );
      if (!mounted) {
        return;
      }
      final navigator = Navigator.maybeOf(context);
      if (navigator != null && navigator.canPop()) {
        navigator.pop(id);
      }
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

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final now = ref.watch(groupsClockProvider).now().toLocal();
    final minor = _parsedMinor;
    final preview = paymentPreviewAmount(minor ?? 0, widget.currency);
    final error = _inlineError(l10n);
    final valid = _valid && !_busy;
    return TeiloSheet(
      key: const Key('custom-payment-sheet'),
      title: l10n.recordPaymentTitle,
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
            l10n.recordCustomLede(widget.groupName),
            style: TeiloTypography.bodyLede,
          ),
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
            key: const Key('custom-payment-amount'),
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
            key: const Key('custom-payment-date'),
            label: l10n.recordPaymentDateLabel,
            value: paymentDateLabel(rawDate: _date, now: now, l10n: l10n),
            onTap: _cycleDate,
          ),
          const SizedBox(height: TeiloSpacing.x6),
          TeiloField(
            key: const Key('custom-payment-note'),
            l10n.recordNoteLabel,
            _noteController,
            placeholder: l10n.recordNotePlaceholder,
          ),
          if (error != null) ...<Widget>[
            const SizedBox(height: TeiloSpacing.x5),
            PaymentErrorNote(error, key: const Key('custom-payment-error')),
          ],
          const SizedBox(height: TeiloSpacing.x7),
          TeiloCta(
            l10n.recordPaymentCta,
            key: const Key('custom-payment-submit'),
            state: valid ? TeiloCtaState.idle : TeiloCtaState.disabled,
            onTap: valid ? _submit : null,
          ),
          const SizedBox(height: TeiloSpacing.x5),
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

/// Shows the custom payment sheet and returns the created settlement id.
Future<String?> showCustomPaymentSheet(
  BuildContext context, {
  required String groupId,
  required String groupName,
  required Currency currency,
  required List<String> memberIds,
  required Map<String, Profile> profiles,
  required String currentUserId,
  Transfer? initialTransfer,
}) {
  return showGeneralDialog<String>(
    context: context,
    barrierColor: TeiloColors.graphite.withValues(alpha: TeiloAlphas.none),
    transitionDuration: TeiloMotion.resolve(context).standard,
    pageBuilder: (dialogContext, animation, secondaryAnimation) {
      return Material(
        type: MaterialType.transparency,
        child: CustomPaymentSheet(
          groupId: groupId,
          groupName: groupName,
          currency: currency,
          memberIds: memberIds,
          profiles: profiles,
          currentUserId: currentUserId,
          initialTransfer: initialTransfer,
        ),
      );
    },
  );
}
