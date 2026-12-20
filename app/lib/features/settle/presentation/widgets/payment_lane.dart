import 'dart:math' as math;

import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/ledger/debt_simplifier.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/money/money.dart';
import 'package:teilo/core/money/money_formatter.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/settle/presentation/widgets/settlement_row.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Dashed payment track with a travelling signal dot.
///
/// Under reduced motion or when [animate] is false the dot rests at the start
/// of the track without animation.
class PaymentTrack extends StatefulWidget {
  /// Creates a payment track.
  const new({
    super.key,
    this.dotSize = TeiloSizes.laneDot,
    this.trackHeight = TeiloSizes.laneTrackHeight,
    this.animate = true,
  });

  /// Dot diameter token.
  final double dotSize;

  /// Track line thickness token.
  final double trackHeight;

  /// Whether the dot travels along the track.
  final bool animate;

  @override
  State<PaymentTrack> createState() => _PaymentTrackState();
}

class _PaymentTrackState extends State<PaymentTrack>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller;
  bool _configured = false;
  bool _reduced = false;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final motion = TeiloMotion.resolve(context);
    _reduced = motion.reducedMotion;
    if (!widget.animate || _reduced) {
      _controller
        ..stop()
        ..value = 0;
      return;
    }
    if (!_configured) {
      _configured = true;
      _controller
        ..duration = motion.laneDot
        ..repeat();
    }
  }

  @override
  void didUpdateWidget(covariant PaymentTrack oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.animate != widget.animate) {
      final motion = TeiloMotion.resolve(context);
      if (widget.animate && !motion.reducedMotion) {
        _controller
          ..duration = motion.laneDot
          ..repeat();
      } else {
        _controller
          ..stop()
          ..value = 0;
      }
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final track = SizedBox(
      height: widget.trackHeight,
      width: double.infinity,
      child: const CustomPaint(
        painter: _DashedTrackPainter(color: TeiloColors.lineStrong),
      ),
    );
    final dot = Container(
      width: widget.dotSize,
      height: widget.dotSize,
      decoration: BoxDecoration(
        shape: BoxShape.circle,
        color: TeiloColors.signal,
        boxShadow: <BoxShadow>[
          BoxShadow(
            color: TeiloColors.signal.withValues(alpha: TeiloAlphas.halo),
            blurRadius: TeiloSpacing.x5,
            spreadRadius: TeiloSpacing.x1,
          ),
        ],
      ),
    );
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : widget.dotSize;
        final travel = math.max(0, width - widget.dotSize).toDouble();
        final Widget moving;
        if (!widget.animate || _reduced) {
          moving = Align(alignment: Alignment.centerLeft, child: dot);
        } else {
          moving = AnimatedBuilder(
            animation: _controller,
            child: dot,
            builder: (context, child) {
              final progress = _controller.value.clamp(0.0, 1.0);
              return Transform.translate(
                offset: Offset(travel * progress, 0),
                child: Align(alignment: Alignment.centerLeft, child: child),
              );
            },
          );
        }
        return SizedBox(
          height: widget.dotSize,
          width: double.infinity,
          child: Stack(
            alignment: Alignment.centerLeft,
            children: <Widget>[
              Center(child: track),
              moving,
            ],
          ),
        );
      },
    );
  }
}

class _DashedTrackPainter extends CustomPainter {
  const new({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..strokeWidth = TeiloSizes.laneTrackHeight
      ..strokeCap = StrokeCap.round;
    final y = size.height / 2;
    const dash = 4.0;
    const gap = 4.0;
    var x = 0.0;
    while (x < size.width) {
      final end = math.min(x + dash, size.width);
      canvas.drawLine(Offset(x, y), Offset(end, y), paint);
      x += dash + gap;
    }
  }

  @override
  bool shouldRepaint(covariant _DashedTrackPainter oldDelegate) {
    return oldDelegate.color != color;
  }
}

/// One suggested payment lane row on Settle up.
class PaymentLane extends StatelessWidget {
  /// Creates a payment lane for [transfer].
  const new({
    super.key,
    required this.transfer,
    required this.currency,
    required this.profiles,
    required this.currentUserId,
    required this.onTap,
  });

  /// Suggested transfer from debtor to creditor.
  final Transfer transfer;

  /// Group currency metadata.
  final Currency currency;

  /// Cached profiles used for names and avatars.
  final Map<String, Profile> profiles;

  /// Signed-in viewer user id.
  final String currentUserId;

  /// Called when the lane is tapped.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final fromName = settleMemberName(
      userId: transfer.from,
      currentUserId: currentUserId,
      profiles: profiles,
      l10n: l10n,
    );
    final toName = settleMemberName(
      userId: transfer.to,
      currentUserId: currentUserId,
      profiles: profiles,
      l10n: l10n,
    );
    final toAriaName = settleMemberName(
      userId: transfer.to,
      currentUserId: currentUserId,
      profiles: profiles,
      l10n: l10n,
      lower: true,
    );
    final amount = MoneyFormatter.format(
      Money(minorUnits: transfer.amountMinor.abs(), currency: currency),
      locale: 'en_US',
    );
    final nameStyle = TeiloTypography.bodyTileTitle.copyWith(
      fontWeight: FontWeight.w600,
    );
    return TeiloInteractive(
      onTap: onTap,
      semanticLabel: l10n.settleLaneAria(fromName, toAriaName, amount),
      borderRadius: TeiloBorders.all(TeiloRadii.key),
      pressedScale: TeiloComponentMetrics.pressedScaleTile,
      minHeight: TeiloSizes.minTouchTarget,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: TeiloSpacing.x5),
        child: Row(
          children: <Widget>[
            SettlementPartyAvatar(
              userId: transfer.from,
              profiles: profiles,
              currentUserId: currentUserId,
              size: TeiloSizes.avatarSmall,
            ),
            const SizedBox(width: TeiloSpacing.x2),
            Flexible(
              child: Text(
                fromName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: nameStyle,
              ),
            ),
            const SizedBox(width: TeiloSpacing.x2),
            const Expanded(child: PaymentTrack()),
            const SizedBox(width: TeiloSpacing.x2),
            SettlementPartyAvatar(
              userId: transfer.to,
              profiles: profiles,
              currentUserId: currentUserId,
              size: TeiloSizes.avatarSmall,
            ),
            const SizedBox(width: TeiloSpacing.x2),
            Flexible(
              child: Text(
                toName,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: nameStyle,
              ),
            ),
            const SizedBox(width: TeiloSpacing.x2),
            Text(amount, maxLines: 1, style: TeiloTypography.rowAmount),
          ],
        ),
      ),
    );
  }
}
