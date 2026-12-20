import 'package:flutter/foundation.dart' show defaultTargetPlatform;
import 'package:flutter/services.dart' show LogicalKeyboardKey;
import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/teilo_cta.dart';
import 'package:teilo/design/components/teilo_tile.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Compact bottom sheet (confirm, sync status, sign out, record payment).
class TeiloHSheet extends StatefulWidget {
  /// Creates a [TeiloHSheet] instance.
  const new({
    super.key,
    this.child,
    this.body,
    this.title,
    this.cancelLabel,
    this.onCancel,
    this.meta,
    this.onDismiss,
    this.dismissSemanticLabel,
  });

  /// Sheet content.
  final Widget? child;

  /// Alias for [child] for callers naming the sheet body explicitly.
  final Widget? body;

  /// Optional header title shown above [child].
  final String? title;

  /// Optional leading Cancel label shown when [title] is set.
  final String? cancelLabel;

  /// Called when Cancel is pressed.
  final VoidCallback? onCancel;

  /// Optional trailing metadata shown with [title].
  final String? meta;

  /// Called when the sheet is dismissed by scrim, Escape/Back or system pop.
  ///
  /// Because the modal uses a [PopScope] with `canPop: false` while this
  /// callback is set, callbacks that close the route must call
  /// `Navigator.pop` (not `maybePop`) to avoid re-entering this callback.
  final VoidCallback? onDismiss;

  /// Optional accessibility label for the scrim.
  final String? dismissSemanticLabel;

  @override
  State<TeiloHSheet> createState() => _TeiloHSheetState();
}

class _TeiloHSheetState extends State<TeiloHSheet>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  late Animation<double> _animation;
  late final FocusScopeNode _scopeNode;
  bool _configured = false;
  bool _reduced = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
    _animation = const AlwaysStoppedAnimation<double>(0);
    _scopeNode = FocusScopeNode(debugLabel: 'TeiloSheetScope');
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _scopeNode.requestFocus();
      }
    });
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final motion = TeiloMotion.resolve(context);
    _reduced = motion.reducedMotion;
    if (_configured) {
      return;
    }
    _configured = true;
    final isIos = defaultTargetPlatform == TargetPlatform.iOS;
    _controller.duration = isIos ? motion.hsheet : motion.hsheetAndroid;
    _animation = _controller.drive(
      CurveTween(curve: isIos ? motion.springCurve : motion.emphasizedCurve),
    );
    if (_reduced) {
      _controller.value = 1;
    } else {
      _controller.forward(from: 0);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    _scopeNode.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final isIos = defaultTargetPlatform == TargetPlatform.iOS;
    final l10n = AppLocalizations.of(context);
    final dismissLabel = widget.dismissSemanticLabel ?? l10n?.dismiss ?? '';
    final bottomInset = MediaQuery.maybeOf(context)?.viewPadding.bottom ?? 0;
    final borderRadius = isIos
        ? TeiloBorders.all(TeiloRadii.sheetCompact)
        : TeiloBorders.top(TeiloRadii.androidCompactSheet);

    final header = widget.title == null
        ? null
        : Padding(
            padding: const EdgeInsets.fromLTRB(
              TeiloSpacing.compactSheetHorizontal,
              TeiloSpacing.x8,
              TeiloSpacing.compactSheetHorizontal,
              TeiloSpacing.x4,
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
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    child: Text(
                      widget.title!,
                      maxLines: 1,
                      style: TeiloTypography.titleSheet,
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
      key: const Key('teilo-hsheet-surface'),
      decoration: BoxDecoration(
        color: TeiloColors.hsheet,
        borderRadius: borderRadius,
        border: isIos ? Border.all(color: TeiloColors.lineHairline) : null,
        boxShadow: const <BoxShadow>[TeiloShadows.sheetCompact],
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (isIos)
            Center(
              child: Container(
                key: const Key('teilo-hsheet-grabber'),
                width: TeiloSizes.sheetGrabberWidth,
                height: TeiloSizes.sheetGrabberHeight,
                margin: const EdgeInsets.only(
                  top: TeiloSpacing.x4,
                  bottom: TeiloSpacing.x1,
                ),
                decoration: BoxDecoration(
                  color: TeiloColors.lineStrong,
                  borderRadius: TeiloBorders.all(TeiloRadii.pill),
                ),
              ),
            ),
          ?header,
          Padding(
            padding: EdgeInsets.fromLTRB(
              TeiloSpacing.compactSheetHorizontal,
              isIos ? TeiloSpacing.x5 : TeiloSpacing.x9,
              TeiloSpacing.compactSheetHorizontal,
              (isIos
                      ? TeiloSpacing.x11
                      : TeiloSizes.androidCompactPaddingBottom) +
                  bottomInset,
            ),
            child: widget.child ?? widget.body ?? const SizedBox.shrink(),
          ),
        ],
      ),
    );

    final bottomInsetPadding = isIos ? TeiloSizes.hsheetInset : 0.0;
    final sheetContent = Padding(
      padding: EdgeInsets.only(
        left: bottomInsetPadding,
        right: bottomInsetPadding,
        bottom: bottomInsetPadding,
      ),
      child: Align(
        alignment: Alignment.bottomCenter,
        child: ConstrainedBox(
          constraints: const BoxConstraints(maxWidth: TeiloSizes.sheetMaxWidth),
          child: SizedBox(width: double.infinity, child: surface),
        ),
      ),
    );

    final scrim = ModalBarrier(
      key: const Key('teilo-hsheet-scrim'),
      dismissible: widget.onDismiss != null,
      onDismiss: widget.onDismiss,
      color: TeiloColors.scrim,
      semanticsLabel: widget.onDismiss != null ? dismissLabel : null,
    );

    if (_reduced) {
      return _wrapModal(
        Stack(
          children: [
            Positioned.fill(child: scrim),
            Positioned(left: 0, right: 0, bottom: 0, child: sheetContent),
          ],
        ),
        label: widget.title ?? dismissLabel,
      );
    }

    final slideOffset = isIos
        ? TeiloComponentMetrics.hsheetIosSlideOffset
        : TeiloComponentMetrics.hsheetAndroidSlideOffset;
    final slide = SlideTransition(
      position: _animation.drive(
        Tween<Offset>(begin: Offset(0, slideOffset), end: Offset.zero),
      ),
      child: sheetContent,
    );
    return _wrapModal(
      Stack(
        children: [
          Positioned.fill(
            child: FadeTransition(opacity: _animation, child: scrim),
          ),
          Positioned(
            left: 0,
            right: 0,
            bottom: 0,
            child: FadeTransition(opacity: _animation, child: slide),
          ),
        ],
      ),
      label: widget.title ?? dismissLabel,
    );
  }

  Widget _wrapModal(Widget child, {required String label}) {
    return BlockSemantics(
      child: PopScope(
        canPop: widget.onDismiss == null,
        onPopInvokedWithResult: (didPop, _) {
          if (!didPop) {
            widget.onDismiss?.call();
          }
        },
        child: Shortcuts(
          shortcuts: const <ShortcutActivator, Intent>{
            SingleActivator(LogicalKeyboardKey.escape): DismissIntent(),
            SingleActivator(LogicalKeyboardKey.goBack): DismissIntent(),
          },
          child: Actions(
            actions: <Type, Action<Intent>>{
              DismissIntent: CallbackAction<DismissIntent>(
                onInvoke: (_) {
                  widget.onDismiss?.call();
                  return null;
                },
              ),
            },
            child: Semantics(
              scopesRoute: true,
              explicitChildNodes: true,
              label: label,
              child: FocusScope(
                node: _scopeNode,
                autofocus: true,
                child: FocusTraversalGroup(child: child),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
