import 'dart:async';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/routes.dart';
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/push/foreground_push.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/time/operational_timings.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/common/presentation/overlays.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

const double _bannerSwipeDismissPixels = 36;
const double _bannerSwipeDismissVelocity = 240;

String _initialsFor(String name) {
  final words = <String>[];
  for (final raw in name.trim().split(RegExp(r'\s+'))) {
    final letters = raw.replaceAll(RegExp('[^A-Za-z0-9]'), '');
    if (letters.isNotEmpty) {
      words.add(letters);
    }
  }
  if (words.isEmpty) {
    return '?';
  }
  if (words.length == 1) {
    final word = words.first;
    return (word.length >= 2 ? word.substring(0, 2) : word).toUpperCase();
  }
  return (words[0][0] + words[1][0]).toUpperCase();
}

TeiloTone _toneForSeed(String seed) {
  if (seed.isEmpty) {
    return TeiloTone.paper;
  }
  var hash = 0;
  for (final unit in seed.codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  const tones = TeiloIcons.avatarTones;
  return tones[hash % tones.length];
}

TeiloTone _toneForColor(int color) {
  const tones = TeiloIcons.avatarTones;
  return tones[(color % tones.length + tones.length) % tones.length];
}

/// Foreground push in-app banner (`ui-spec.md` §3.4).
///
/// Consumes [foregroundPushStreamProvider]: one banner at a time, replaced by
/// a new message, dismissed by tap, swipe up or after ~4 s. Tapping syncs and
/// then opens the expense, payments or group target safely.
class InAppBanner extends ConsumerStatefulWidget {
  /// Creates an in-app banner host.
  const new({super.key});

  @override
  ConsumerState<InAppBanner> createState() => _InAppBannerState();
}

class _InAppBannerState extends ConsumerState<InAppBanner>
    with SingleTickerProviderStateMixin {
  // Cancelled in dispose() before the widget is unmounted.
  // ignore: cancel_subscriptions
  StreamSubscription<ForegroundPushEvent>? _subscription;
  Stream<ForegroundPushEvent>? _sourceStream;
  late final AnimationController _exitController;
  Timer? _holdTimer;
  ForegroundPushEvent? _event;
  String? _actorName;
  int? _actorColor;
  bool _exiting = false;
  bool _dragging = false;
  double _dragDy = 0;
  int _generation = 0;

  @override
  void initState() {
    super.initState();
    _exitController = AnimationController(vsync: this, value: 0);
    _subscribeTo(ref.read(foregroundPushStreamProvider));
  }

  void _subscribeTo(Stream<ForegroundPushEvent> stream) {
    if (identical(stream, _sourceStream)) {
      return;
    }
    final previous = _subscription;
    if (previous != null) {
      unawaited(previous.cancel());
    }
    _sourceStream = stream;
    _subscription = stream.listen(_onEvent, onError: (Object _) {});
  }

  @override
  void dispose() {
    final subscription = _subscription;
    _subscription = null;
    _sourceStream = null;
    if (subscription != null) {
      unawaited(subscription.cancel());
    }
    _holdTimer?.cancel();
    _exitController.dispose();
    super.dispose();
  }

  void _onEvent(ForegroundPushEvent event) {
    if (!mounted) {
      return;
    }
    _holdTimer?.cancel();
    _exitController
      ..stop()
      ..value = 0;
    _generation++;
    setState(() {
      _event = event;
      _actorName = null;
      _actorColor = null;
      _exiting = false;
      _dragging = false;
      _dragDy = 0;
    });
    _holdTimer = Timer(OperationalTimings.foregroundBannerHold, () {
      if (mounted) {
        _dismiss();
      }
    });
    final actorId = event.actorId;
    if (actorId != null && actorId.isNotEmpty) {
      unawaited(_loadActor(event, actorId));
    }
  }

  Future<void> _loadActor(ForegroundPushEvent event, String actorId) async {
    try {
      final profile = await ref
          .read(appDatabaseProvider)
          .profilesDao
          .getProfile(actorId);
      if (!mounted || !identical(_event, event) || profile == null) {
        return;
      }
      setState(() {
        _actorName = profile.displayName;
        _actorColor = profile.avatarColor;
      });
    } on Object {
      // Actor lookup is best-effort; the banner still shows the event text.
    }
  }

  void _dismiss({bool immediate = false}) {
    final event = _event;
    if (event == null || !mounted) {
      return;
    }
    _holdTimer?.cancel();
    _holdTimer = null;
    final generation = ++_generation;
    final motion = TeiloMotion.resolve(context);
    if (immediate ||
        motion.reducedMotion ||
        motion.bannerOut.inMicroseconds <= 0) {
      _exitController
        ..stop()
        ..value = 0;
      setState(() {
        _event = null;
        _exiting = false;
        _dragging = false;
        _dragDy = 0;
      });
      return;
    }
    _exitController
      ..stop()
      ..duration = motion.bannerOut;
    setState(() {
      _exiting = true;
    });
    unawaited(
      _exitController.forward(from: 0).then((_) {
        if (!mounted || generation != _generation) {
          return;
        }
        _exitController.value = 0;
        setState(() {
          _event = null;
          _exiting = false;
          _dragging = false;
          _dragDy = 0;
        });
      }),
    );
  }

  Future<String> _resolveLocation(ForegroundPushEvent event) async {
    if (!mounted) {
      return TeiloRoutes.groups;
    }
    final groupId = event.groupId;
    if (groupId.isEmpty) {
      return TeiloRoutes.groups;
    }
    try {
      final db = ref.read(appDatabaseProvider);
      final group = await db.groupsDao.getGroup(groupId);
      if (group == null || !mounted) {
        return TeiloRoutes.groups;
      }
      final auth = ref.read(authControllerProvider);
      if (auth is! AuthSignedIn) {
        return TeiloRoutes.groups;
      }
      final member = await db.groupMembersDao.getMember(groupId, auth.userId);
      if (!mounted) {
        return TeiloRoutes.groups;
      }
      if (member == null) {
        return TeiloRoutes.groups;
      }
      if (member.leftAt != null) {
        return TeiloRoutes.accountLeftGroup(groupId);
      }
      final expenseId = event.expenseId;
      if (expenseId != null && expenseId.isNotEmpty) {
        return TeiloRoutes.expense(groupId, expenseId);
      }
      final settlementId = event.settlementId;
      if (settlementId != null && settlementId.isNotEmpty) {
        return TeiloRoutes.groupPayments(groupId);
      }
      return TeiloRoutes.group(groupId);
    } on Object {
      return TeiloRoutes.groups;
    }
  }

  Future<void> _handleTap() async {
    final event = _event;
    if (event == null || _exiting) {
      return;
    }
    _dismiss();
    try {
      await ref.read(syncControllerProvider.notifier).syncNow();
    } on Object {
      // Deep-linking still proceeds with local data after a sync failure.
    }
    if (!mounted) {
      return;
    }
    final location = await _resolveLocation(event);
    if (!mounted) {
      return;
    }
    final router = GoRouter.maybeOf(context);
    if (router != null) {
      router.go(location);
    }
  }

  @override
  Widget build(BuildContext context) {
    _subscribeTo(ref.watch(foregroundPushStreamProvider));
    final event = _event;
    if (event == null) {
      return const SizedBox.shrink();
    }
    final l10n = AppLocalizations.of(context)!;
    final isIos = Theme.of(context).platform == TargetPlatform.iOS;
    final motion = TeiloMotion.resolve(context);
    final rawActor = event.title.split(' · ').first.trim();
    final actorName = (_actorName != null && _actorName!.trim().isNotEmpty)
        ? _actorName!.trim()
        : (rawActor.isEmpty ? event.title : rawActor);
    final initials = _initialsFor(actorName);
    final tone = _actorColor != null
        ? _toneForColor(_actorColor!)
        : _toneForSeed(event.actorId ?? actorName);
    final top = teiloBannerTopOffset(isIos: isIos);

    final banner = TeiloBanner(
      title: event.title,
      body: event.body,
      time: l10n.bannerTimeNow,
      initials: initials,
      tone: tone,
      onTap: () {
        unawaited(_handleTap());
      },
    );

    final Widget interactive = GestureDetector(
      key: const Key('in-app-banner'),
      behavior: HitTestBehavior.translucent,
      onVerticalDragStart: (_) {
        _dragging = true;
        _dragDy = 0;
      },
      onVerticalDragUpdate: (details) {
        if (_dragging) {
          _dragDy += details.delta.dy;
        }
      },
      onVerticalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        final shouldDismiss =
            velocity < -_bannerSwipeDismissVelocity ||
            _dragDy < -_bannerSwipeDismissPixels;
        _dragging = false;
        _dragDy = 0;
        if (shouldDismiss) {
          _dismiss();
        }
      },
      child: banner,
    );

    final Widget animated;
    if (motion.reducedMotion) {
      animated = interactive;
    } else {
      final exit = _exitController.drive(
        CurveTween(curve: motion.easeStandard),
      );
      animated = SlideTransition(
        key: const Key('in-app-banner-exit'),
        position: exit.drive(
          Tween<Offset>(
            begin: Offset.zero,
            end: const Offset(0, TeiloComponentMetrics.bannerExitSlideOffset),
          ),
        ),
        child: ScaleTransition(
          scale: exit.drive(
            Tween<double>(begin: 1, end: TeiloComponentMetrics.bannerExitScale),
          ),
          child: interactive,
        ),
      );
    }

    return Positioned(
      top: top,
      left: TeiloSpacing.x5,
      right: TeiloSpacing.x5,
      child: animated,
    );
  }
}
