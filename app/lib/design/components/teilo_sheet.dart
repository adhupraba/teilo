import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/teilo_cta.dart';
import 'package:teilo/design/components/teilo_tile.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Full-height modal sheet with grabber, header and scrollable body.
class TeiloSheet extends StatefulWidget {
  /// Creates a [TeiloSheet] instance.
  const new({
    super.key,
    required this.title,
    this.child,
    this.body,
    this.cancelLabel,
    this.onCancel,
    this.meta,
    this.onDismiss,
    this.dismissSemanticLabel,
    this.bodyBottomPadding = 0,
  });

  /// Sheet title centred in the header.
  final String title;

  /// Scrollable body content.
  final Widget? child;

  /// Alias for [child] for callers naming the scrollable body explicitly.
  final Widget? body;

  /// Optional leading Cancel text button label.
  final String? cancelLabel;

  /// Called when Cancel is pressed.
  final VoidCallback? onCancel;

  /// Optional trailing mono metadata label.
  final String? meta;

  /// Called when the scrim is tapped.
  final VoidCallback? onDismiss;

  /// Optional accessibility label for the scrim.
  final String? dismissSemanticLabel;

  /// Extra bottom body padding, for example for an open keypad.
  final double bodyBottomPadding;

  @override
  State<TeiloSheet> createState() => _TeiloSheetState();
}

class _TeiloSheetState extends State<TeiloSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late Animation<double> _animation;
  bool _configured = false;
  bool _reduced = false;
  bool _isIos = true;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
    _animation = const AlwaysStoppedAnimation<double>(0);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final motion = TeiloMotion.resolve(context);
    _isIos = defaultTargetPlatform == TargetPlatform.iOS;
    _reduced = motion.reducedMotion;
    if (_configured) {
      return;
    }
    _configured = true;
    final duration = _isIos ? motion.sheet : motion.sheetAndroid;
    final curve = _isIos ? motion.easeStandard : motion.emphasizedCurve;
    _controller.duration = duration;
    _animation = _controller.drive(CurveTween(curve: curve));
    if (_reduced) {
      _controller.value = 1;
    } else {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isIos = defaultTargetPlatform == TargetPlatform.iOS;
    final l10n = AppLocalizations.of(context);
    final dismissLabel =
        widget.dismissSemanticLabel ?? l10n?.dismiss ?? widget.title;
    final topInset = isIos
        ? TeiloSizes.sheetTopIos
        : TeiloSizes.sheetTopAndroid;
    final radius = isIos ? TeiloRadii.sheet : TeiloRadii.sheetAndroid;
    final borderRadius = TeiloBorders.top(radius);
    final bottomInset = MediaQuery.maybeOf(context)?.viewPadding.bottom ?? 0;

    final header = Padding(
      padding: const EdgeInsets.fromLTRB(
        TeiloSpacing.x9,
        TeiloSpacing.x2,
        TeiloSpacing.x9,
        TeiloSpacing.x2,
      ),
      child: Row(
        children: [
          if (widget.cancelLabel != null)
            Flexible(
              child: Align(
                alignment: Alignment.centerLeft,
                child: TeiloTextButton(
                  widget.cancelLabel!,
                  onTap: widget.onCancel,
                ),
              ),
            ),
          Expanded(
            flex: 3,
            child: Center(
              child: FittedBox(
                fit: BoxFit.scaleDown,
                child: Text(
                  widget.title,
                  maxLines: 1,
                  style: TeiloTypography.titleSheet,
                ),
              ),
            ),
          ),
          if (widget.meta != null)
            Flexible(
              child: Align(
                alignment: Alignment.centerRight,
                child: Text(
                  widget.meta!.toUpperCase(),
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TeiloTypography.labelMonoSmall.copyWith(
                    color: TeiloColors.muted,
                  ),
                ),
              ),
            ),
        ],
      ),
    );

    final surface = Container(
      key: const Key('teilo-sheet-surface'),
      decoration: BoxDecoration(
        color: TeiloColors.sheet,
        borderRadius: borderRadius,
        border: isIos
            ? const Border(top: BorderSide(color: TeiloColors.lineHairline))
            : null,
        boxShadow: const <BoxShadow>[TeiloShadows.sheetFull],
      ),
      child: Padding(
        padding: EdgeInsets.only(
          top: isIos ? 0 : TeiloSizes.androidSheetPaddingTop,
        ),
        child: Column(
          children: [
            if (isIos)
              Center(
                child: Container(
                  key: const Key('teilo-sheet-grabber'),
                  width: TeiloSizes.sheetGrabberWidth,
                  height: TeiloSizes.sheetGrabberHeight,
                  margin: const EdgeInsets.only(
                    top: TeiloSpacing.x4,
                    bottom: TeiloSpacing.x2,
                  ),
                  decoration: BoxDecoration(
                    color: TeiloColors.lineStrong,
                    borderRadius: TeiloBorders.all(TeiloRadii.pill),
                  ),
                ),
              ),
            header,
            Expanded(
              child: SingleChildScrollView(
                key: const Key('teilo-sheet-body'),
                padding: EdgeInsets.fromLTRB(
                  TeiloSpacing.sheetHorizontal,
                  TeiloSpacing.x4,
                  TeiloSpacing.sheetHorizontal,
                  TeiloSpacing.x16 + bottomInset + widget.bodyBottomPadding,
                ),
                child: widget.child ?? widget.body ?? const SizedBox.shrink(),
              ),
            ),
          ],
        ),
      ),
    );

    final scrim = Semantics(
      container: true,
      button: widget.onDismiss != null,
      label: dismissLabel,
      onTap: widget.onDismiss,
      excludeSemantics: true,
      child: GestureDetector(
        key: const Key('teilo-sheet-scrim'),
        behavior: HitTestBehavior.opaque,
        onTap: widget.onDismiss,
        child: const ColoredBox(color: TeiloColors.scrim),
      ),
    );
    final Widget positioned = Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: TeiloSizes.sheetMaxWidth),
        child: SizedBox.expand(child: surface),
      ),
    );

    if (_reduced) {
      return Stack(
        children: [
          Positioned.fill(child: scrim),
          Positioned(
            top: topInset,
            left: 0,
            right: 0,
            bottom: 0,
            child: positioned,
          ),
        ],
      );
    }

    final slideOffset = isIos ? 1.05 : 0.06;
    final slide = SlideTransition(
      position: _animation.drive(
        Tween<Offset>(begin: Offset(0, slideOffset), end: Offset.zero),
      ),
      child: positioned,
    );
    final sheetChild = isIos
        ? slide
        : FadeTransition(opacity: _animation, child: slide);
    return Stack(
      children: [
        Positioned.fill(
          child: FadeTransition(opacity: _animation, child: scrim),
        ),
        Positioned(
          top: topInset,
          left: 0,
          right: 0,
          bottom: 0,
          child: sheetChild,
        ),
      ],
    );
  }
}
