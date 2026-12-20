import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/teilo_tile.dart';
import 'package:teilo/design/tokens/tokens.dart';

/// Labelled text field tile from `ui-spec.md` §4.
class TeiloField extends StatefulWidget {
  /// Creates a [TeiloField] instance.
  const new(
    this.label,
    this.controller, {
    super.key,
    this.placeholder,
    this.readOnly = false,
    this.obscureText = false,
    this.keyboardType,
    this.autofillHints,
    this.errorText,
    this.helperText,
    this.onFocusChanged,
  });

  /// Field label rendered as an uppercase mono kicker above the value.
  final String label;

  /// Caller-owned text controller.
  final TextEditingController controller;

  /// Placeholder hint shown while empty.
  final String? placeholder;

  /// Whether the field is read-only at 72 % opacity with a lock icon.
  final bool readOnly;

  /// Whether to obscure entered text.
  final bool obscureText;

  /// Platform keyboard type.
  final TextInputType? keyboardType;

  /// Platform autofill hints.
  final Iterable<String>? autofillHints;

  /// Inline validation error shown below the field in rose.
  final String? errorText;

  /// Supporting helper text shown below the field.
  final String? helperText;

  /// Optional callback invoked when focus enters or leaves the field.
  final ValueChanged<bool>? onFocusChanged;

  @override
  State<TeiloField> createState() => _TeiloFieldState();
}

class _TeiloFieldState extends State<TeiloField> {
  late final FocusNode _focusNode;

  @override
  void initState() {
    super.initState();
    _focusNode = FocusNode(debugLabel: 'TeiloField')..addListener(_onFocus);
  }

  @override
  void dispose() {
    _focusNode
      ..removeListener(_onFocus)
      ..dispose();
    super.dispose();
  }

  void _onFocus() {
    if (mounted) {
      setState(() {});
    }
    widget.onFocusChanged?.call(_focusNode.hasFocus);
  }

  @override
  Widget build(BuildContext context) {
    final focused = _focusNode.hasFocus;
    const valueStyle = TeiloTypography.fieldValue;
    const placeholderStyle = TeiloTypography.fieldPlaceholder;
    final radius = TeiloBorders.all(TeiloRadii.key);

    final input = Material(
      type: MaterialType.transparency,
      child: TextField(
        controller: widget.controller,
        focusNode: _focusNode,
        readOnly: widget.readOnly,
        obscureText: widget.obscureText,
        keyboardType: widget.keyboardType,
        autofillHints: widget.autofillHints,
        style: valueStyle,
        cursorColor: TeiloColors.signal,
        decoration: InputDecoration.collapsed(
          hintText: widget.placeholder,
          hintStyle: placeholderStyle,
        ),
      ),
    );

    final surface = Container(
      key: const Key('teilo-field-surface'),
      padding: const EdgeInsets.fromLTRB(
        TeiloSpacing.x7,
        TeiloSpacing.x5,
        TeiloSpacing.x7,
        TeiloSpacing.x6,
      ),
      decoration: BoxDecoration(
        color: TeiloColors.panel,
        borderRadius: radius,
        border: Border.all(color: TeiloColors.lineHairline),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  widget.label.toUpperCase(),
                  maxLines: 1,
                  softWrap: false,
                  overflow: TextOverflow.ellipsis,
                  style: TeiloTypography.labelMono,
                ),
              ),
              if (widget.readOnly)
                const Icon(
                  LucideIcons.lock,
                  size: TeiloSizes.iconSmall,
                  color: TeiloColors.faint,
                ),
            ],
          ),
          const SizedBox(height: TeiloSpacing.x1),
          input,
        ],
      ),
    );

    final field = Stack(
      clipBehavior: Clip.none,
      children: [
        surface,
        if (focused)
          Positioned(
            left: -TeiloSizes.focusOffset,
            top: -TeiloSizes.focusOffset,
            right: -TeiloSizes.focusOffset,
            bottom: -TeiloSizes.focusOffset,
            child: IgnorePointer(
              child: DecoratedBox(
                key: const Key('teilo-focus-ring'),
                decoration: BoxDecoration(
                  border: Border.all(
                    color: TeiloColors.signal,
                    width: TeiloSizes.focusRing,
                  ),
                  borderRadius: radius,
                ),
              ),
            ),
          ),
      ],
    );

    final messages = <Widget>[
      if (widget.errorText != null)
        Padding(
          padding: const EdgeInsets.only(
            top: TeiloSpacing.x1,
            left: TeiloSpacing.x1,
          ),
          child: Text(
            widget.errorText!,
            style: TeiloTypography.labelMonoSmall.copyWith(
              color: TeiloColors.rose,
            ),
          ),
        ),
      if (widget.helperText != null)
        Padding(
          padding: const EdgeInsets.only(
            top: TeiloSpacing.x1,
            left: TeiloSpacing.x1,
          ),
          child: Text(
            widget.helperText!,
            style: TeiloTypography.labelMonoSmall.copyWith(
              color: TeiloColors.faint,
            ),
          ),
        ),
    ];

    return Semantics(
      container: true,
      label: widget.label,
      readOnly: widget.readOnly,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Opacity(
            opacity: widget.readOnly ? TeiloAlphas.readOnly : TeiloAlphas.full,
            child: field,
          ),
          ...messages,
        ],
      ),
    );
  }
}
