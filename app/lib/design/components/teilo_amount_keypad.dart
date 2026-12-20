import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/teilo_key.dart';
import 'package:teilo/design/components/teilo_tile.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Glass amount keypad with an exact-minor-units digit model and caret.
class TeiloAmountKeypad extends StatefulWidget {
  /// Creates a [TeiloAmountKeypad] instance.
  const new(
    this.controller, {
    super.key,
    this.wholeUnits = false,
    this.onDone,
    this.currencySymbol,
    this.hint,
    this.doneLabel,
  });

  /// Caller-owned controller holding the raw typed digits (up to ten).
  final TextEditingController controller;

  /// Whether the currency has exponent 0 (whole units, no decimals).
  final bool wholeUnits;

  /// Called when the Done key is pressed.
  final VoidCallback? onDone;

  /// Optional currency symbol shown before the digits.
  final String? currencySymbol;

  /// Optional hint override; defaults to the localized keypad hint.
  final String? hint;

  /// Optional Done label override; defaults to the localized label.
  final String? doneLabel;

  @override
  State<TeiloAmountKeypad> createState() => _TeiloAmountKeypadState();
}

class _TeiloAmountKeypadState extends State<TeiloAmountKeypad>
    with SingleTickerProviderStateMixin {
  static const int _maxDigits = 10;

  late final AnimationController _caretController;
  bool _configured = false;
  bool _reduced = false;

  @override
  void initState() {
    super.initState();
    _caretController = AnimationController(vsync: this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final motion = TeiloMotion.resolve(context);
    _reduced = motion.reducedMotion;
    if (_reduced) {
      _caretController
        ..stop()
        ..value = 0;
      _configured = true;
      return;
    }
    if (_configured) {
      return;
    }
    _configured = true;
    _caretController
      ..duration = motion.pulse
      ..repeat(reverse: true);
  }

  @override
  void dispose() {
    _caretController.dispose();
    super.dispose();
  }

  void _append(String addition) {
    final current = widget.controller.text;
    if (current.length >= _maxDigits) {
      return;
    }
    final remaining = _maxDigits - current.length;
    final clipped = addition.length > remaining
        ? addition.substring(0, remaining)
        : addition;
    var combined = '$current$clipped';
    while (combined.length > 1 && combined.startsWith('0')) {
      combined = combined.substring(1);
    }
    _setText(combined);
  }

  void _delete() {
    final current = widget.controller.text;
    if (current.isEmpty) {
      return;
    }
    _setText(current.substring(0, current.length - 1));
  }

  void _setText(String text) {
    widget.controller.value = TextEditingValue(
      text: text,
      selection: TextSelection.collapsed(offset: text.length),
    );
  }

  String _formatDigits(String digits) {
    if (widget.wholeUnits) {
      return digits.isEmpty ? '0' : digits;
    }
    final raw = digits.isEmpty ? '0' : digits;
    final padded = raw.padLeft(3, '0');
    final major = padded.substring(0, padded.length - 2);
    final minor = padded.substring(padded.length - 2);
    final trimmedMajor = major.replaceFirst(RegExp(r'^0+(?=\d)'), '');
    return '$trimmedMajor.$minor';
  }

  Widget _buildKey({
    required String label,
    required VoidCallback onTap,
    required Key key,
    required String semanticLabel,
    bool isDelete = false,
  }) {
    final textStyle = TeiloTypography.rowAmount.copyWith(
      fontSize: 22,
      fontWeight: FontWeight.w700,
      color: TeiloColors.paper,
      fontVariations: const <FontVariation>[FontVariation('wdth', 105)],
    );
    return Expanded(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 3),
        child: TeiloInteractive(
          key: key,
          onTap: onTap,
          semanticLabel: semanticLabel,
          borderRadius: TeiloBorders.all(TeiloRadii.lg),
          pressedScale: 0.95,
          minHeight: 52,
          child: Container(
            height: 52,
            decoration: BoxDecoration(
              color: TeiloColors.paper.withValues(alpha: 0.1),
              borderRadius: TeiloBorders.all(TeiloRadii.lg),
            ),
            alignment: Alignment.center,
            child: isDelete
                ? const Icon(
                    LucideIcons.delete,
                    size: TeiloSizes.iconFab,
                    color: TeiloColors.paper,
                  )
                : FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(label, style: textStyle),
                  ),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final hint =
        widget.hint ??
        (widget.wholeUnits ? l10n?.keypadWholeHint : l10n?.keypadCentsHint) ??
        '';
    final doneLabel = widget.doneLabel ?? l10n?.done ?? '';
    final deleteLabel = l10n?.keypadDelete ?? '';

    final hintStyle = TeiloTypography.labelMono.copyWith(
      fontSize: 9,
      fontWeight: FontWeight.w600,
      letterSpacing: 9 * 0.05,
      height: 1.2,
      color: TeiloColors.paper,
    );
    final amountStyle = TeiloTypography.amount.copyWith(
      fontSize: 40,
      height: 1,
      color: TeiloColors.paper,
      fontFeatures: TeiloTypography.tabularFigures,
    );
    final symbolStyle = amountStyle.copyWith(
      fontSize: 22,
      color: TeiloColors.signal,
    );

    final rows = <Widget>[
      Row(
        children: [
          _buildKey(
            label: '1',
            key: const ValueKey('teilo-keypad-1'),
            semanticLabel: '1',
            onTap: () => _append('1'),
          ),
          _buildKey(
            label: '2',
            key: const ValueKey('teilo-keypad-2'),
            semanticLabel: '2',
            onTap: () => _append('2'),
          ),
          _buildKey(
            label: '3',
            key: const ValueKey('teilo-keypad-3'),
            semanticLabel: '3',
            onTap: () => _append('3'),
          ),
        ],
      ),
      Row(
        children: [
          _buildKey(
            label: '4',
            key: const ValueKey('teilo-keypad-4'),
            semanticLabel: '4',
            onTap: () => _append('4'),
          ),
          _buildKey(
            label: '5',
            key: const ValueKey('teilo-keypad-5'),
            semanticLabel: '5',
            onTap: () => _append('5'),
          ),
          _buildKey(
            label: '6',
            key: const ValueKey('teilo-keypad-6'),
            semanticLabel: '6',
            onTap: () => _append('6'),
          ),
        ],
      ),
      Row(
        children: [
          _buildKey(
            label: '7',
            key: const ValueKey('teilo-keypad-7'),
            semanticLabel: '7',
            onTap: () => _append('7'),
          ),
          _buildKey(
            label: '8',
            key: const ValueKey('teilo-keypad-8'),
            semanticLabel: '8',
            onTap: () => _append('8'),
          ),
          _buildKey(
            label: '9',
            key: const ValueKey('teilo-keypad-9'),
            semanticLabel: '9',
            onTap: () => _append('9'),
          ),
        ],
      ),
      Row(
        children: [
          _buildKey(
            label: '00',
            key: const ValueKey('teilo-keypad-00'),
            semanticLabel: '00',
            onTap: () => _append('00'),
          ),
          _buildKey(
            label: '0',
            key: const ValueKey('teilo-keypad-0'),
            semanticLabel: '0',
            onTap: () => _append('0'),
          ),
          _buildKey(
            label: 'delete',
            key: const Key('teilo-keypad-delete'),
            semanticLabel: deleteLabel,
            isDelete: true,
            onTap: _delete,
          ),
        ],
      ),
    ];

    return TeiloGlassSurface(
      style: GlassStyle.liquid,
      borderRadius: TeiloBorders.top(TeiloRadii.xxl),
      padding: const EdgeInsets.fromLTRB(
        TeiloSpacing.x4,
        TeiloSpacing.x5,
        TeiloSpacing.x4,
        TeiloSpacing.x12,
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  hint,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: hintStyle,
                ),
              ),
              const SizedBox(width: TeiloSpacing.x4),
              TeiloKey(
                doneLabel,
                variant: TeiloKeyVariant.signal,
                size: TeiloKeySize.small,
                onTap: widget.onDone,
              ),
            ],
          ),
          const SizedBox(height: TeiloSpacing.x2),
          SizedBox(
            width: double.infinity,
            child: FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerRight,
              child: ValueListenableBuilder<TextEditingValue>(
                valueListenable: widget.controller,
                builder: (context, value, _) {
                  return Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      if (widget.currencySymbol != null)
                        Text(widget.currencySymbol!, style: symbolStyle),
                      Text(_formatDigits(value.text), style: amountStyle),
                      AnimatedBuilder(
                        animation: _caretController,
                        builder: (context, child) {
                          final opacity = _reduced
                              ? 1.0
                              : 1 - _caretController.value.clamp(0.0, 1.0);
                          return Opacity(opacity: opacity, child: child);
                        },
                        child: Container(
                          key: const Key('teilo-keypad-caret'),
                          width: TeiloSizes.flashBarWidth,
                          height: 32,
                          margin: const EdgeInsets.only(left: TeiloSpacing.x2),
                          decoration: BoxDecoration(
                            color: TeiloColors.signal,
                            borderRadius: TeiloBorders.all(2),
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: TeiloSpacing.x5),
          for (var index = 0; index < rows.length; index++) ...[
            if (index > 0) const SizedBox(height: 6),
            rows[index],
          ],
        ],
      ),
    );
  }
}
