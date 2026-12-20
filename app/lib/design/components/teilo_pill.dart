import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/teilo_tile.dart';
import 'package:teilo/design/tokens/tokens.dart';

/// Sync status variants for [TeiloSyncPill].
enum TeiloSyncStatus {
  /// Synced / idle: acid dot.
  idle,

  /// Alias of [idle] for callers naming the synced state explicitly.
  synced,

  /// Syncing: signal border with pulsing signal dot.
  syncing,

  /// Pending outbox rows: signal dot.
  pending,

  /// Offline: rose border/dot and rose tint fill.
  offline,

  /// Retrying after an error: signal border with pulsing signal dot.
  retrying,
}

/// Alias for [TeiloSyncStatus] used by sync callers.
typedef TeiloSyncPillStatus = TeiloSyncStatus;

/// 38 px sync status pill with dot, border and pulse variants.
class TeiloSyncPill extends StatefulWidget {
  /// Creates a [TeiloSyncPill] instance.
  const new(this.status, this.label, {super.key});

  /// Current sync state.
  final TeiloSyncStatus status;

  /// Caller-provided label rendered uppercase mono.
  final String label;

  @override
  State<TeiloSyncPill> createState() => _TeiloSyncPillState();
}

class _TeiloSyncPillState extends State<TeiloSyncPill>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;
  bool _configured = false;
  bool _reduced = false;

  bool get _pulses =>
      widget.status == TeiloSyncStatus.syncing ||
      widget.status == TeiloSyncStatus.retrying;

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(vsync: this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final motion = TeiloMotion.resolve(context);
    _reduced = motion.reducedMotion;
    _configured = true;
    _sync(motion);
  }

  @override
  void didUpdateWidget(TeiloSyncPill oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.status != widget.status) {
      _sync(TeiloMotion.resolve(context));
    }
  }

  void _sync(TeiloMotionData motion) {
    if (_pulses && !_reduced) {
      _pulse
        ..duration = motion.pulse
        ..repeat(reverse: true);
    } else {
      _pulse
        ..stop()
        ..value = 0;
    }
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final motion = TeiloMotion.resolve(context);
    if (_configured && motion.reducedMotion != _reduced) {
      _reduced = motion.reducedMotion;
      _sync(motion);
    }
    final status = widget.status;
    final isOffline = status == TeiloSyncStatus.offline;
    final isSyncing = status == TeiloSyncStatus.syncing;
    final isRetrying = status == TeiloSyncStatus.retrying;
    final isPending = status == TeiloSyncStatus.pending;
    final pulses = (isSyncing || isRetrying) && !motion.reducedMotion;

    final Color dotColor;
    if (isOffline) {
      dotColor = TeiloColors.rose;
    } else if (isSyncing || isPending || isRetrying) {
      dotColor = TeiloColors.signal;
    } else {
      dotColor = TeiloColors.acid;
    }

    final Color borderColor;
    if (isOffline) {
      borderColor = TeiloColors.rose.withValues(
        alpha: TeiloAlphas.borderOffline,
      );
    } else if (isSyncing) {
      borderColor = TeiloColors.signal.withValues(
        alpha: TeiloAlphas.borderSyncing,
      );
    } else if (isRetrying) {
      borderColor = TeiloColors.signal.withValues(
        alpha: TeiloAlphas.borderSoft,
      );
    } else {
      borderColor = TeiloColors.lineHairline;
    }

    final dot = Container(
      width: TeiloComponentMetrics.dotSize,
      height: TeiloComponentMetrics.dotSize,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: dotColor,
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: dotColor.withValues(alpha: TeiloAlphas.halo),
            spreadRadius: TeiloComponentMetrics.dotHaloSpread,
          ),
        ],
      ),
    );

    final animatedDot = pulses
        ? FadeTransition(
            opacity: _pulse.drive(
              Tween<double>(begin: 1, end: TeiloAlphas.pulseOpacity),
            ),
            child: ScaleTransition(
              scale: _pulse.drive(
                Tween<double>(begin: 1, end: TeiloComponentMetrics.pulseScale),
              ),
              child: dot,
            ),
          )
        : dot;

    final pill = AnimatedContainer(
      duration: motion.quick,
      curve: motion.easeStandard,
      height: TeiloComponentMetrics.pillHeight,
      padding: const EdgeInsets.symmetric(
        horizontal: TeiloComponentMetrics.pillPaddingHorizontal,
      ),
      decoration: BoxDecoration(
        color: isOffline ? TeiloColors.roseTint08 : TeiloColors.panel,
        borderRadius: TeiloBorders.all(TeiloRadii.pill),
        border: Border.all(color: borderColor),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          animatedDot,
          const SizedBox(width: TeiloSpacing.x4),
          Text(
            widget.label.toUpperCase(),
            maxLines: 1,
            softWrap: false,
            style: TeiloTypography.syncPillLabel,
          ),
        ],
      ),
    );

    return Semantics(
      container: true,
      label: widget.label,
      excludeSemantics: true,
      child: pill,
    );
  }
}
