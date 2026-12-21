import 'dart:async';
import 'dart:math' as math;

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/sync/notice_controller.dart';
import 'package:teilo/core/time/operational_timings.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/common/presentation/notice_copy.dart';
import 'package:teilo/features/common/presentation/overlays.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Root-hosted typed notice toast (`ui-spec.md` §3.2–§3.3).
///
/// Mounted in `MaterialApp.builder` above the navigator so notices render on
/// auth and signed-out routes as well as inside the tab shell. The shell
/// supplies its bottom clearance through [overlayBottomInsetProvider] so the
/// toast sits above the nav/FAB; the overlay never blocks the stage outside
/// the toast itself. While a modal sheet or dialog is presented the toast is
/// suppressed and its auto-dismiss timer is paused, then resumes on close so
/// it can never intercept or obscure modal controls.
class NoticeToastOverlay extends ConsumerStatefulWidget {
  /// Creates a notice toast overlay, optionally wrapping [child].
  const new({super.key, this.child, this.bottomInset});

  /// Content below the toast (normally the navigator).
  final Widget? child;

  /// Explicit bottom offset override, primarily for golden/widget tests.
  final double? bottomInset;

  @override
  ConsumerState<NoticeToastOverlay> createState() => _NoticeToastOverlayState();
}

class _NoticeToastOverlayState extends ConsumerState<NoticeToastOverlay> {
  Timer? _holdTimer;
  Timer? _exitTimer;
  NoticeEvent? _lastCurrent;
  NoticeEvent? _exitEvent;
  NoticeEvent? _namesEvent;
  Future<NoticeNames>? _namesFuture;
  bool _exiting = false;
  bool _modalOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) {
        return;
      }
      _modalOpen = ref.read(modalRouteDepthProvider) > 0;
      _handleState(ref.read(noticeControllerProvider));
    });
  }

  @override
  void dispose() {
    _holdTimer?.cancel();
    _exitTimer?.cancel();
    super.dispose();
  }

  void _cancelTimers() {
    _holdTimer?.cancel();
    _holdTimer = null;
    _exitTimer?.cancel();
    _exitTimer = null;
  }

  void _handleState(NoticeState state) {
    final current = state.current;
    if (current == null) {
      _cancelTimers();
      _lastCurrent = null;
      _exitEvent = null;
      _exiting = false;
      return;
    }
    final exitCompleted = _exiting && _exitTimer == null;
    if (current != _lastCurrent || exitCompleted) {
      _cancelTimers();
      _lastCurrent = current;
      _exitEvent = null;
      _exiting = false;
      if (!_modalOpen) {
        _scheduleHold(current);
      }
      return;
    }
    if (!_modalOpen && !_exiting && _holdTimer == null && _exitTimer == null) {
      _scheduleHold(current);
    }
  }

  void _handleModalChanged(bool open) {
    if (_modalOpen == open) {
      return;
    }
    _modalOpen = open;
    if (open) {
      _cancelTimers();
      _exitEvent = null;
      _exiting = false;
      return;
    }
    final current = ref.read(noticeControllerProvider).current;
    if (current != null) {
      _lastCurrent = current;
      _exitEvent = null;
      _exiting = false;
      _scheduleHold(current);
    }
  }

  void _scheduleHold(NoticeEvent event) {
    _holdTimer?.cancel();
    _holdTimer = null;
    if (_modalOpen) {
      return;
    }
    _holdTimer = Timer(OperationalTimings.noticeToastHold, () {
      _holdTimer = null;
      if (mounted) {
        _beginExit(event);
      }
    });
  }

  void _beginExit(NoticeEvent event) {
    if (!mounted || _modalOpen || _exiting) {
      return;
    }
    final current = ref.read(noticeControllerProvider).current;
    if (current != event) {
      return;
    }
    _holdTimer?.cancel();
    _holdTimer = null;
    final motion = TeiloMotion.resolve(context);
    final duration = motion.bannerOut;
    if (motion.reducedMotion || duration.inMicroseconds <= 0) {
      _cancelTimers();
      _lastCurrent = null;
      _exitEvent = null;
      _exiting = false;
      ref.read(noticeControllerProvider.notifier).dismiss();
      return;
    }
    setState(() {
      _exiting = true;
      _exitEvent = event;
    });
    _exitTimer?.cancel();
    _exitTimer = Timer(duration, () {
      _exitTimer = null;
      if (!mounted) {
        return;
      }
      final active = ref.read(noticeControllerProvider).current;
      if (active == event && !_modalOpen) {
        _lastCurrent = null;
        _exitEvent = null;
        _exiting = false;
        ref.read(noticeControllerProvider.notifier).dismiss();
      } else if (active != event) {
        _exitEvent = null;
        _exiting = false;
      }
    });
  }

  void _requestDismiss(NoticeEvent event) {
    _beginExit(event);
  }

  Future<NoticeNames> _loadNames(
    NoticeEvent event,
    AppLocalizations l10n,
  ) async {
    if (event is! ConflictNotice) {
      return const NoticeNames();
    }
    try {
      final db = ref.read(appDatabaseProvider);
      return await resolveNoticeNames(db: db, event: event, l10n: l10n);
    } on Object {
      return const NoticeNames();
    }
  }

  Future<NoticeNames> _namesFor(NoticeEvent event, AppLocalizations l10n) {
    if (_namesEvent == event && _namesFuture != null) {
      return _namesFuture!;
    }
    _namesEvent = event;
    _namesFuture = _loadNames(event, l10n);
    return _namesFuture!;
  }

  @override
  Widget build(BuildContext context) {
    ref.listen<NoticeState>(noticeControllerProvider, (previous, next) {
      _handleState(next);
    });
    ref.listen<bool>(
      modalRouteDepthProvider.select((depth) => depth > 0),
      (previous, next) => _handleModalChanged(next),
    );
    final l10n = AppLocalizations.of(context)!;
    final current = ref.watch(noticeControllerProvider).current;
    final modalOpen = ref.watch(modalRouteDepthProvider) > 0;
    final child = widget.child ?? const SizedBox.expand();
    final padding = MediaQuery.paddingOf(context);
    final shellInset = ref.watch(overlayBottomInsetProvider);
    final motion = TeiloMotion.resolve(context);
    final bottom =
        widget.bottomInset ??
        padding.bottom + (shellInset > 0 ? shellInset : TeiloSpacing.x20);
    final left = math.max(TeiloSpacing.x6, padding.left);
    final right = math.max(TeiloSpacing.x6, padding.right);
    final visible = current != null && !modalOpen;
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        child,
        if (visible)
          Positioned(
            left: left,
            right: right,
            bottom: bottom,
            child: Builder(
              builder: (context) {
                final event = current;
                final exiting = _exiting && _exitEvent == event;
                final toast = FutureBuilder<NoticeNames>(
                  key: ValueKey<NoticeEvent>(event),
                  future: _namesFor(event, l10n),
                  builder: (context, snapshot) {
                    final text = noticeCopyForEvent(
                      l10n,
                      event,
                      names: snapshot.data ?? const NoticeNames(),
                    );
                    return TeiloNoticeToast(
                      text,
                      () => _requestDismiss(event),
                      key: const Key('notice-toast'),
                    );
                  },
                );
                if (motion.reducedMotion) {
                  return toast;
                }
                return AnimatedSlide(
                  offset: exiting
                      ? const Offset(
                          0,
                          -TeiloComponentMetrics.noticeSlideOffset,
                        )
                      : Offset.zero,
                  duration: motion.bannerOut,
                  curve: motion.easeStandard,
                  child: AnimatedScale(
                    scale: exiting ? TeiloComponentMetrics.noticeScaleFrom : 1,
                    duration: motion.bannerOut,
                    curve: motion.easeStandard,
                    child: toast,
                  ),
                );
              },
            ),
          ),
      ],
    );
  }
}
