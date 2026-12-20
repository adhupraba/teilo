import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/teilo_tile.dart';
import 'package:teilo/design/tokens/tokens.dart';

/// Visual variants for [TeiloKey].
enum TeiloKeyVariant {
  /// Panel surface with hairline border and paper label.
  standard,

  /// Signal fill with ink label.
  signal,

  /// Panel surface with rose border/label for destructive actions.
  danger,
}

/// Size variants for [TeiloKey].
enum TeiloKeySize {
  /// Default 44 px visual height (48 dp hit target).
  standard,

  /// Compact 34 px visual height (48 dp hit target).
  small,

  /// Tall 54 px visual height used for secondary full-width actions.
  tall,
}

/// Liquid Glass key button from `ui-spec.md` §4.
class TeiloKey extends StatelessWidget {
  /// Creates a [TeiloKey] instance.
  const new(
    this.label, {
    super.key,
    this.onTap,
    this.icon,
    this.variant = TeiloKeyVariant.standard,
    this.size = TeiloKeySize.standard,
    this.fullWidth = false,
    this.enabled = true,
    this.semanticLabel,
  });

  /// Button label; rendered uppercase mono regardless of case.
  final String label;

  /// Tap callback; ignored when [enabled] is false.
  final VoidCallback? onTap;

  /// Optional leading icon.
  final IconData? icon;

  /// Visual variant.
  final TeiloKeyVariant variant;

  /// Size variant.
  final TeiloKeySize size;

  /// Whether the key stretches across the available width.
  final bool fullWidth;

  /// Whether the key accepts interaction.
  final bool enabled;

  /// Optional accessibility label overriding [label].
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final visualHeight = switch (size) {
      TeiloKeySize.standard => TeiloSizes.key,
      TeiloKeySize.small => TeiloSizes.keySmall,
      TeiloKeySize.tall => TeiloSizes.tallKey,
    };
    final radius = switch (size) {
      TeiloKeySize.standard => TeiloRadii.key,
      TeiloKeySize.small => TeiloRadii.md,
      TeiloKeySize.tall => TeiloRadii.lg,
    };
    final horizontalPadding = size == TeiloKeySize.small
        ? TeiloSpacing.x6
        : TeiloSpacing.x7;
    final fontSize = switch (size) {
      TeiloKeySize.standard => 10.0,
      TeiloKeySize.small => 9.0,
      TeiloKeySize.tall => 11.0,
    };
    final hasLabel = label.isNotEmpty;

    final Color background;
    final Color borderColor;
    final Color foreground;
    if (!enabled) {
      background = TeiloColors.panel2;
      borderColor = TeiloColors.lineHairline;
      foreground = TeiloColors.faint;
    } else {
      switch (variant) {
        case TeiloKeyVariant.standard:
          background = TeiloColors.panel;
          borderColor = TeiloColors.lineHairline;
          foreground = TeiloColors.paper;
        case TeiloKeyVariant.signal:
          background = TeiloColors.signal;
          borderColor = TeiloColors.signal;
          foreground = TeiloColors.ink;
        case TeiloKeyVariant.danger:
          background = TeiloColors.panel;
          borderColor = TeiloColors.roseBorder35;
          foreground = TeiloColors.rose;
      }
    }

    final labelStyle = TeiloTypography.labelMono.copyWith(
      fontSize: fontSize,
      fontWeight: FontWeight.w700,
      letterSpacing: fontSize * 0.08,
      height: 1,
      color: foreground,
    );

    final content = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (icon != null)
          Icon(icon, size: TeiloSizes.iconSmall, color: foreground),
        if (icon != null && hasLabel) const SizedBox(width: TeiloSpacing.x3),
        if (hasLabel)
          Text(
            label.toUpperCase(),
            maxLines: 1,
            softWrap: false,
            overflow: TextOverflow.ellipsis,
            style: labelStyle,
          ),
      ],
    );

    final visual = Container(
      height: visualHeight,
      width: fullWidth ? double.infinity : null,
      constraints: BoxConstraints(
        minWidth: hasLabel
            ? (size == TeiloKeySize.small ? 0 : TeiloSizes.key)
            : visualHeight,
      ),
      padding: EdgeInsets.symmetric(
        horizontal: hasLabel ? horizontalPadding : 0,
      ),
      decoration: BoxDecoration(
        color: background,
        borderRadius: TeiloBorders.all(radius),
        border: Border.all(color: borderColor),
      ),
      alignment: Alignment.center,
      child: FittedBox(fit: BoxFit.scaleDown, child: content),
    );

    final sized = fullWidth
        ? SizedBox(width: double.infinity, child: visual)
        : visual;

    return TeiloInteractive(
      onTap: enabled ? onTap : null,
      enabled: enabled,
      semanticLabel: semanticLabel ?? label,
      borderRadius: TeiloBorders.all(radius),
      minWidth: fullWidth ? null : TeiloSizes.minTouchTarget,
      minHeight: TeiloSizes.minTouchTarget,
      child: sized,
    );
  }
}
