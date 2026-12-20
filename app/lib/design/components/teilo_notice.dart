import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/teilo_tile.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Bottom floating non-blocking notice toast with `role=status` semantics.
class TeiloNoticeToast extends StatefulWidget {
  /// Creates a [TeiloNoticeToast] instance.
  const new(this.text, this.onDismiss, {super.key, this.dismissLabel});

  /// Plain-language notice text passed by the caller.
  final String text;

  /// Called when the dismiss button is activated.
  final VoidCallback onDismiss;

  /// Optional dismiss label override; defaults to the localized `OK`.
  final String? dismissLabel;

  @override
  State<TeiloNoticeToast> createState() => _TeiloNoticeToastState();
}

class _TeiloNoticeToastState extends State<TeiloNoticeToast>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  Animation<double> _animation = const AlwaysStoppedAnimation<double>(1);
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
      _configured = true;
      return;
    }
    if (_configured) {
      return;
    }
    _configured = true;
    _controller.duration = motion.banner;
    _animation = _controller.drive(CurveTween(curve: motion.springCurve));
    _controller.forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    final dismissLabel = widget.dismissLabel ?? l10n?.ok ?? '';
    final card = Container(
      padding: const EdgeInsets.fromLTRB(14, 6, 8, 6),
      decoration: BoxDecoration(
        color: TeiloColors.panel2,
        borderRadius: TeiloBorders.all(18),
        border: Border.all(color: TeiloColors.signalBorder42),
        boxShadow: const <BoxShadow>[
          BoxShadow(
            color: TeiloColors.sheetShadow,
            offset: Offset(0, 18),
            blurRadius: 40,
            spreadRadius: -18,
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 7,
            height: 7,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: TeiloColors.signal,
              boxShadow: <BoxShadow>[
                BoxShadow(
                  color: TeiloColors.signal.withValues(alpha: 0.2),
                  spreadRadius: 3,
                ),
              ],
            ),
          ),
          const SizedBox(width: TeiloSpacing.x5),
          Expanded(
            child: Text(
              widget.text,
              style: TeiloTypography.bodySmall.copyWith(
                fontSize: 12.5,
                height: 1.4,
                color: TeiloColors.paper,
              ),
            ),
          ),
          TeiloInteractive(
            onTap: widget.onDismiss,
            semanticLabel: dismissLabel,
            borderRadius: TeiloBorders.all(TeiloRadii.sm),
            pressedScale: 0.95,
            minWidth: TeiloSizes.minTouchTarget,
            minHeight: TeiloSizes.minTouchTarget,
            child: Center(
              child: Text(
                dismissLabel,
                style: TeiloTypography.body.copyWith(
                  fontSize: 12.5,
                  fontWeight: FontWeight.w600,
                  color: TeiloColors.signal,
                ),
              ),
            ),
          ),
        ],
      ),
    );

    if (_reduced) {
      return Semantics(container: true, liveRegion: true, child: card);
    }

    return Semantics(
      container: true,
      liveRegion: true,
      child: FadeTransition(
        opacity: _animation,
        child: SlideTransition(
          position: _animation.drive(
            Tween<Offset>(begin: const Offset(0, -0.25), end: Offset.zero),
          ),
          child: ScaleTransition(
            scale: _animation.drive(Tween<double>(begin: 0.94, end: 1)),
            child: card,
          ),
        ),
      ),
    );
  }
}
