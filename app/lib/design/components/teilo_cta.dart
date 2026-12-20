import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/teilo_tile.dart';
import 'package:teilo/design/motion/draw_check.dart';
import 'package:teilo/design/tokens/tokens.dart';

/// States of the primary [TeiloCta] button.
enum TeiloCtaState {
  /// Signal fill with glow shadow and ink label.
  idle,

  /// In-flight state showing [TeiloCta.onBusyLabel] while non-interactive.
  busy,

  /// Success state with acid fill and drawn check.
  saved,

  /// Disabled `panel2`/`faint` surface without shadow or press.
  disabled,

  /// Rose destructive fill with ink label.
  danger,
}

/// Full-width primary call-to-action from `ui-spec.md` §4.
class TeiloCta extends StatelessWidget {
  /// Creates a [TeiloCta] instance.
  const new(
    this.label, {
    super.key,
    this.onTap,
    this.state = TeiloCtaState.idle,
    this.onBusyLabel,
    this.icon,
  });

  /// Button label; rendered uppercase mono.
  final String label;

  /// Tap callback; only invoked in [TeiloCtaState.idle] or danger.
  final VoidCallback? onTap;

  /// Current visual and interaction state.
  final TeiloCtaState state;

  /// Optional label shown while [state] is [TeiloCtaState.busy].
  final String? onBusyLabel;

  /// Optional leading icon rendered before the label.
  final IconData? icon;

  @override
  Widget build(BuildContext context) {
    final motion = TeiloMotion.resolve(context);
    final interactive =
        state == TeiloCtaState.idle || state == TeiloCtaState.danger;
    final effectiveLabel = state == TeiloCtaState.busy
        ? (onBusyLabel ?? label)
        : label;
    final isDisabled = state == TeiloCtaState.disabled;

    final fill = switch (state) {
      TeiloCtaState.idle || TeiloCtaState.busy => TeiloColors.signal,
      TeiloCtaState.saved => TeiloColors.acid,
      TeiloCtaState.disabled => TeiloColors.panel2,
      TeiloCtaState.danger => TeiloColors.rose,
    };
    final foreground = isDisabled ? TeiloColors.faint : TeiloColors.ink;
    final shadows = switch (state) {
      TeiloCtaState.idle ||
      TeiloCtaState.busy => const <BoxShadow>[TeiloShadows.cta],
      TeiloCtaState.saved => <BoxShadow>[
        TeiloShadows.cta.copyWith(
          color: TeiloColors.acid.withValues(alpha: TeiloAlphas.shadowMedium),
        ),
      ],
      TeiloCtaState.danger => <BoxShadow>[
        TeiloShadows.cta.copyWith(
          color: TeiloColors.rose.withValues(alpha: TeiloAlphas.shadowMedium),
        ),
      ],
      TeiloCtaState.disabled => const <BoxShadow>[],
    };

    final labelStyle = TeiloTypography.labelCta.copyWith(color: foreground);

    final content = Row(
      mainAxisSize: MainAxisSize.min,
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        if (state == TeiloCtaState.saved) ...[
          const DrawCheck(
            size: TeiloComponentMetrics.ctaIconSize,
            circleColor: null,
            strokeWidth: TeiloComponentMetrics.ctaCheckStroke,
          ),
          const SizedBox(width: TeiloSpacing.x3),
        ] else if (icon != null) ...[
          Icon(
            icon,
            size: TeiloComponentMetrics.ctaIconSize,
            color: foreground,
          ),
          const SizedBox(width: TeiloSpacing.x3),
        ],
        Text(
          effectiveLabel.toUpperCase(),
          maxLines: 1,
          softWrap: false,
          overflow: TextOverflow.ellipsis,
          style: labelStyle,
        ),
      ],
    );

    final button = AnimatedContainer(
      duration: motion.standard,
      curve: motion.easeStandard,
      constraints: const BoxConstraints(minHeight: TeiloSizes.ctaHeight),
      width: double.infinity,
      padding: const EdgeInsets.symmetric(
        horizontal: TeiloComponentMetrics.ctaPaddingHorizontal,
        vertical: TeiloComponentMetrics.ctaPaddingVertical,
      ),
      decoration: BoxDecoration(
        color: fill,
        borderRadius: TeiloBorders.all(TeiloRadii.cta),
        boxShadow: shadows,
      ),
      child: Center(
        child: Opacity(
          opacity: state == TeiloCtaState.busy
              ? TeiloAlphas.busy
              : TeiloAlphas.full,
          child: FittedBox(fit: BoxFit.scaleDown, child: content),
        ),
      ),
    );

    return SizedBox(
      width: double.infinity,
      child: TeiloInteractive(
        onTap: interactive ? onTap : null,
        enabled: interactive,
        semanticLabel: effectiveLabel,
        borderRadius: TeiloBorders.all(TeiloRadii.cta),
        pressedScale: TeiloComponentMetrics.pressedScaleCta,
        minHeight: TeiloSizes.ctaHeight,
        child: button,
      ),
    );
  }
}

/// Text-only action variants from `ui-spec.md` §4.
enum TeiloTextButtonVariant {
  /// Signal 14 px 600 standard text action.
  standard,

  /// Centered uppercase mono muted quiet action.
  quiet,

  /// Inline action embedded inside body copy.
  inline,

  /// Rose destructive text action.
  danger,

  /// Centered full-width secondary action row.
  linkrow,
}

/// Text button with [TeiloTextButtonVariant] styles.
class TeiloTextButton extends StatelessWidget {
  /// Creates a [TeiloTextButton] instance.
  const new(
    this.label, {
    super.key,
    this.variant = TeiloTextButtonVariant.standard,
    this.onTap,
  });

  /// Text label passed by the caller.
  final String label;

  /// Visual variant.
  final TeiloTextButtonVariant variant;

  /// Tap callback.
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final baseUi = TeiloTypography.textButton.copyWith(
      color: switch (variant) {
        TeiloTextButtonVariant.danger => TeiloColors.rose,
        _ => TeiloColors.signal,
      },
    );
    final quiet = variant == TeiloTextButtonVariant.quiet;
    final style = quiet ? TeiloTypography.quietTextButton : baseUi;
    final text = Text(
      quiet ? label.toUpperCase() : label,
      maxLines: 1,
      softWrap: false,
      overflow: TextOverflow.ellipsis,
      style: style,
    );

    final Widget child;
    if (variant == TeiloTextButtonVariant.linkrow) {
      child = SizedBox(
        width: double.infinity,
        child: Center(child: text),
      );
    } else if (variant == TeiloTextButtonVariant.quiet) {
      child = SizedBox(
        height: TeiloComponentMetrics.textButtonQuietHeight,
        child: Center(child: text),
      );
    } else if (variant == TeiloTextButtonVariant.inline) {
      child = text;
    } else {
      child = SizedBox(
        height: TeiloComponentMetrics.textButtonHeight,
        child: Center(child: text),
      );
    }

    final minWidth = variant == TeiloTextButtonVariant.inline
        ? null
        : TeiloSizes.minTouchTarget;
    final minHeight = variant == TeiloTextButtonVariant.inline
        ? null
        : TeiloSizes.minTouchTarget;
    final padded = variant == TeiloTextButtonVariant.inline
        ? child
        : Padding(
            padding: const EdgeInsets.symmetric(horizontal: TeiloSpacing.x1),
            child: child,
          );

    return TeiloInteractive(
      onTap: onTap,
      semanticLabel: label,
      pressedScale: TeiloComponentMetrics.pressedScaleTextButton,
      borderRadius: TeiloBorders.all(TeiloRadii.sm),
      minWidth: minWidth,
      minHeight: minHeight,
      child: padded,
    );
  }
}
