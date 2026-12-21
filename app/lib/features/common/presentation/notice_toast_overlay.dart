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
/// the toast itself.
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
  Timer? _dismissTimer;
  NoticeEvent? _lastCurrent;
  NoticeEvent? _namesEvent;
  Future<NoticeNames>? _namesFuture;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) {
        _handleState(ref.read(noticeControllerProvider));
      }
    });
  }

  @override
  void dispose() {
    _dismissTimer?.cancel();
    super.dispose();
  }

  void _handleState(NoticeState state) {
    final current = state.current;
    if (current == null) {
      _dismissTimer?.cancel();
      _dismissTimer = null;
      _lastCurrent = null;
      return;
    }
    if (current != _lastCurrent || _dismissTimer == null) {
      _scheduleDismiss(current);
    }
  }

  void _scheduleDismiss(NoticeEvent event) {
    _dismissTimer?.cancel();
    _lastCurrent = event;
    _dismissTimer = Timer(OperationalTimings.noticeToastHold, () {
      _dismissTimer = null;
      if (!mounted) {
        return;
      }
      final current = ref.read(noticeControllerProvider).current;
      if (current == event) {
        ref.read(noticeControllerProvider.notifier).dismiss();
      }
    });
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
    final l10n = AppLocalizations.of(context)!;
    final current = ref.watch(noticeControllerProvider).current;
    final modalOpen = ref.watch(modalRouteDepthProvider) > 0;
    final child = widget.child ?? const SizedBox.expand();
    final padding = MediaQuery.paddingOf(context);
    final shellInset = ref.watch(overlayBottomInsetProvider);
    final bottom =
        widget.bottomInset ??
        padding.bottom + (shellInset > 0 ? shellInset : TeiloSpacing.x20);
    final left = math.max(TeiloSpacing.x6, padding.left);
    final right = math.max(TeiloSpacing.x6, padding.right);
    return Stack(
      fit: StackFit.expand,
      children: <Widget>[
        child,
        if (current != null)
          Positioned(
            left: left,
            right: right,
            bottom: bottom,
            child: IgnorePointer(
              ignoring: modalOpen,
              child: FutureBuilder<NoticeNames>(
                key: ValueKey<NoticeEvent>(current),
                future: _namesFor(current, l10n),
                builder: (context, snapshot) {
                  final text = noticeCopyForEvent(
                    l10n,
                    current,
                    names: snapshot.data ?? const NoticeNames(),
                  );
                  return TeiloNoticeToast(
                    text,
                    () => ref.read(noticeControllerProvider.notifier).dismiss(),
                    key: const Key('notice-toast'),
                  );
                },
              ),
            ),
          ),
      ],
    );
  }
}
