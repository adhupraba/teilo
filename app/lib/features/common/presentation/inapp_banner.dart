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

class _InAppBannerState extends ConsumerState<InAppBanner> {
  // Cancelled in dispose() before the widget is unmounted.
  // ignore: cancel_subscriptions
  StreamSubscription<ForegroundPushEvent>? _subscription;
  Timer? _holdTimer;
  Timer? _exitTimer;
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
    _subscription = ref
        .read(foregroundPushStreamProvider)
        .listen(_onEvent, onError: (Object _) {});
  }

  @override
  void dispose() {
    final subscription = _subscription;
    _subscription = null;
    if (subscription != null) {
      unawaited(subscription.cancel());
    }
    _holdTimer?.cancel();
    _exitTimer?.cancel();
    super.dispose();
  }

  void _onEvent(ForegroundPushEvent event) {
    _holdTimer?.cancel();
    _exitTimer?.cancel();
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
    if (event == null) {
      return;
    }
    _holdTimer?.cancel();
    _holdTimer = null;
    _exitTimer?.cancel();
    _exitTimer = null;
    final generation = ++_generation;
    final reduced = MediaQuery.maybeOf(context)?.disableAnimations ?? false;
    if (immediate || reduced) {
      if (mounted) {
        setState(() {
          _event = null;
          _exiting = false;
          _dragging = false;
          _dragDy = 0;
        });
      }
      return;
    }
    final duration = TeiloMotion.resolve(context).bannerOut;
    setState(() {
      _exiting = true;
    });
    if (duration.inMicroseconds <= 0) {
      if (mounted && generation == _generation) {
        setState(() {
          _event = null;
          _exiting = false;
        });
      }
      return;
    }
    _exitTimer = Timer(duration, () {
      _exitTimer = null;
      if (!mounted || generation != _generation) {
        return;
      }
      setState(() {
        _event = null;
        _exiting = false;
        _dragging = false;
        _dragDy = 0;
      });
    });
  }

  Future<String> _resolveLocation(ForegroundPushEvent event) async {
    final groupId = event.groupId;
    if (groupId.isEmpty) {
      return TeiloRoutes.groups;
    }
    try {
      final db = ref.read(appDatabaseProvider);
      final group = await db.groupsDao.getGroup(groupId);
      if (group == null) {
        return TeiloRoutes.groups;
      }
      final auth = ref.read(authControllerProvider);
      final userId = auth is AuthSignedIn ? auth.userId : '';
      if (userId.isNotEmpty) {
        final member = await db.groupMembersDao.getMember(groupId, userId);
        if (member != null && member.leftAt != null) {
          return TeiloRoutes.accountLeftGroup(groupId);
        }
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
      animated = AnimatedSlide(
        offset: _exiting
            ? const Offset(0, TeiloComponentMetrics.bannerExitSlideOffset)
            : Offset.zero,
        duration: motion.bannerOut,
        curve: motion.easeStandard,
        child: AnimatedOpacity(
          opacity: _exiting ? TeiloAlphas.none : TeiloAlphas.full,
          duration: motion.bannerOut,
          curve: motion.easeStandard,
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
