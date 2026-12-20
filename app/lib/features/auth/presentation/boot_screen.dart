import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/teilo_tile.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/auth/presentation/widgets/auth_scaffold.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

const double _tileGap = TeiloSpacing.x5;
const double _shimmerWidthFactor = 0.55;
const double _shimmerOrigin = -1.6;
const double _shimmerSpan = 3.2;
const double _tileRiseDistance = 18;
const double _progressTrackRadius = TeiloRadii.pill;

/// Branded boot / splash screen (`ui-spec.md` §5.1).
///
/// Shows the bento tile skeletons with a finite shimmer sweep, rising wordmark
/// letters, `Opening ledger` progress row and signal bar, then an upward clip
/// wipe. Reduced motion renders the final static state immediately and the
/// router moves straight to the destination once boot settles.
class BootScreen extends StatefulWidget {
  /// Creates the boot screen.
  const new({super.key});

  /// Total visible motion duration used by golden tests and the wipe.
  static Duration get timelineDuration =>
      TeiloMotion.boot + TeiloMotion.bootWipe;

  @override
  State<BootScreen> createState() => _BootScreenState();
}

class _BootScreenState extends State<BootScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _configured = false;
  Duration _fillDuration = TeiloMotion.boot;
  Duration _totalDuration = BootScreen.timelineDuration;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final motion = TeiloMotion.resolve(context);
    _fillDuration = motion.boot;
    _totalDuration = motion.boot + motion.bootWipe;
    if (motion.reducedMotion) {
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
    _controller
      ..duration = _totalDuration
      ..forward(from: 0);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final motion = TeiloMotion.resolve(context);
    final reduced = motion.reducedMotion;
    final totalMicros = _totalDuration.inMicroseconds;
    final fillMicros = _fillDuration.inMicroseconds;

    return Scaffold(
      key: const Key('boot-surface'),
      backgroundColor: TeiloColors.graphite,
      body: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final timeline = reduced ? 1.0 : _controller.value;
          final elapsed = timeline * totalMicros;
          final progress = reduced
              ? 1.0
              : fillMicros <= 0
              ? 1.0
              : (elapsed / fillMicros).clamp(0.0, 1.0);
          final wipe = reduced
              ? 0.0
              : totalMicros <= fillMicros
              ? 0.0
              : ((elapsed - fillMicros) / (totalMicros - fillMicros)).clamp(
                  0.0,
                  1.0,
                );
          final wipeCurve = motion.easeEnter.transform(wipe);
          final percent = (progress * 100).round();
          final percentLabel = l10n.bootPercent(percent);
          final visibleFraction = 1 - wipeCurve;

          final content = Stack(
            fit: StackFit.expand,
            children: <Widget>[
              const AuthBackdrop(),
              Padding(
                padding: const EdgeInsets.fromLTRB(
                  TeiloSpacing.authHorizontal,
                  TeiloSpacing.x31 + TeiloSpacing.x5,
                  TeiloSpacing.authHorizontal,
                  TeiloSpacing.x31,
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: <Widget>[
                    _BootBento(
                      elapsedMicros: elapsed,
                      reduced: reduced,
                      motion: motion,
                    ),
                    const Spacer(),
                    _BootWordmark(
                      elapsedMicros: elapsed,
                      reduced: reduced,
                      motion: motion,
                    ),
                    const SizedBox(height: TeiloSpacing.x6),
                    Semantics(
                      container: true,
                      liveRegion: true,
                      label: '${l10n.bootOpening} $percentLabel',
                      excludeSemantics: true,
                      child: Row(
                        children: <Widget>[
                          Expanded(
                            child: Text(
                              l10n.bootOpening,
                              style: TeiloTypography.labelMono,
                            ),
                          ),
                          Text(
                            percentLabel,
                            style: TeiloTypography.withTabularFigures(
                              TeiloTypography.labelMono.copyWith(
                                color: TeiloColors.paper,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: TeiloSpacing.x6),
                    _BootProgressBar(progress: progress),
                  ],
                ),
              ),
            ],
          );

          return ClipRect(
            clipper: _BootWipeClipper(visibleFraction: visibleFraction),
            child: content,
          );
        },
      ),
    );
  }
}

class _BootBento extends StatelessWidget {
  const new({
    required this.elapsedMicros,
    required this.reduced,
    required this.motion,
  });

  final double elapsedMicros;
  final bool reduced;
  final TeiloMotionData motion;

  double _rise(double delayFactor, int index) {
    if (reduced) {
      return 1;
    }
    final delay = motion.stagger.inMicroseconds * delayFactor * index;
    final duration = motion.contentIos.inMicroseconds;
    if (duration <= 0) {
      return 1;
    }
    final raw = ((elapsedMicros - delay) / duration).clamp(0.0, 1.0);
    return motion.easeStandard.transform(raw);
  }

  double _shimmer() {
    if (reduced) {
      return 0.5;
    }
    final sweepMs = motion.sweep.inMicroseconds;
    if (sweepMs <= 0) {
      return 0.5;
    }
    return ((elapsedMicros % sweepMs) / sweepMs).clamp(0.0, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final shimmer = _shimmer();
    return ExcludeSemantics(
      child: Column(
        children: <Widget>[
          _RisingTile(
            progress: _rise(0, 0),
            child: _BootTile(
              height: TeiloSizes.authBentoLargeHeight,
              base: TeiloColors.paper,
              paper: true,
              shimmer: shimmer,
            ),
          ),
          const SizedBox(height: _tileGap),
          Row(
            children: <Widget>[
              Expanded(
                child: _RisingTile(
                  progress: _rise(3, 1),
                  child: _BootTile(
                    height: TeiloSizes.authBentoSmallHeight,
                    base: TeiloColors.signal,
                    shimmer: shimmer,
                    signal: true,
                  ),
                ),
              ),
              const SizedBox(width: _tileGap),
              Expanded(
                child: _RisingTile(
                  progress: _rise(6, 2),
                  child: _BootTile(
                    height: TeiloSizes.authBentoSmallHeight,
                    base: TeiloColors.panel,
                    shimmer: shimmer,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _RisingTile extends StatelessWidget {
  const new({required this.progress, required this.child});

  final double progress;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: AlwaysStoppedAnimation<double>(progress),
      child: Transform.translate(
        offset: Offset(0, _tileRiseDistance * (1 - progress)),
        child: child,
      ),
    );
  }
}

class _BootTile extends StatelessWidget {
  const new({
    required this.height,
    required this.base,
    required this.shimmer,
    this.paper = false,
    this.signal = false,
  });

  final double height;
  final Color base;
  final double shimmer;
  final bool paper;
  final bool signal;

  @override
  Widget build(BuildContext context) {
    final radius = TeiloBorders.all(TeiloRadii.xl);
    final transparent = base.withValues(alpha: TeiloAlphas.none);
    final highlight = paper
        ? TeiloColors.ink.withValues(alpha: TeiloAlphas.inkTint)
        : TeiloColors.paper.withValues(alpha: TeiloAlphas.inkTint);
    final band = DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          colors: <Color>[transparent, highlight, transparent],
          stops: const <double>[0.25, 0.5, 0.75],
        ),
      ),
    );
    final x = _shimmerOrigin + _shimmerSpan * shimmer;
    return SizedBox(
      height: height,
      child: ClipRRect(
        borderRadius: radius,
        child: DecoratedBox(
          decoration: BoxDecoration(
            color: base,
            borderRadius: radius,
            border: paper || signal
                ? null
                : Border.all(color: TeiloColors.lineHairline),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              Align(
                alignment: Alignment(x, 0),
                child: FractionallySizedBox(
                  widthFactor: _shimmerWidthFactor,
                  heightFactor: 1,
                  child: band,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BootWordmark extends StatelessWidget {
  const new({
    required this.elapsedMicros,
    required this.reduced,
    required this.motion,
  });

  final double elapsedMicros;
  final bool reduced;
  final TeiloMotionData motion;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final letters = l10n.appTitle.split('');
    const baseStyle = TeiloTypography.bootWordmark;
    final letterDuration = motion.bar.inMicroseconds;
    final stagger = motion.stagger.inMicroseconds * 2;

    return Semantics(
      label: l10n.appTitle,
      excludeSemantics: true,
      child: FittedBox(
        fit: BoxFit.scaleDown,
        alignment: Alignment.centerLeft,
        child: ClipRect(
          child: Row(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.end,
            children: <Widget>[
              for (var index = 0; index < letters.length; index++)
                Builder(
                  builder: (context) {
                    final isLast = index == letters.length - 1;
                    final double progress;
                    if (reduced) {
                      progress = 1;
                    } else {
                      final delay = stagger * index;
                      if (letterDuration <= 0) {
                        progress = 1;
                      } else {
                        final raw = ((elapsedMicros - delay) / letterDuration)
                            .clamp(0.0, 1.0);
                        progress = motion.springCurve.transform(raw);
                      }
                    }
                    final style = isLast
                        ? baseStyle.copyWith(color: TeiloColors.signal)
                        : baseStyle;
                    return Transform.translate(
                      offset: Offset(
                        0,
                        (baseStyle.fontSize ?? 0) * (1 - progress),
                      ),
                      child: Text(letters[index], style: style),
                    );
                  },
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _BootProgressBar extends StatelessWidget {
  const new({required this.progress});

  final double progress;

  @override
  Widget build(BuildContext context) {
    return Container(
      height: TeiloSizes.bootProgressHeight,
      decoration: BoxDecoration(
        color: TeiloColors.chartTrack,
        borderRadius: TeiloBorders.all(_progressTrackRadius),
      ),
      clipBehavior: Clip.antiAlias,
      child: Align(
        alignment: Alignment.centerLeft,
        child: FractionallySizedBox(
          widthFactor: progress.clamp(0.0, 1.0),
          heightFactor: 1,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: TeiloColors.signal,
              borderRadius: TeiloBorders.all(_progressTrackRadius),
            ),
          ),
        ),
      ),
    );
  }
}

class _BootWipeClipper extends CustomClipper<Rect> {
  const new({required this.visibleFraction});

  final double visibleFraction;

  @override
  Rect getClip(Size size) {
    return Rect.fromLTRB(0, 0, size.width, size.height * visibleFraction);
  }

  @override
  bool shouldReclip(covariant _BootWipeClipper oldClipper) {
    return oldClipper.visibleFraction != visibleFraction;
  }
}
