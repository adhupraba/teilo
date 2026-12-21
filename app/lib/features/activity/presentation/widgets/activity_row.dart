import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/activity/data/activity_repository.dart';

/// Deterministic avatar tone for an activity actor's cached profile.
TeiloTone activityAvatarTone(int? avatarColor) {
  if (avatarColor == null) {
    return TeiloTone.dim;
  }
  const tones = TeiloIcons.avatarTones;
  return tones[(avatarColor % tones.length + tones.length) % tones.length];
}

/// One Activity feed row with actor avatar, copy, amount and effect subline.
class ActivityRow extends StatelessWidget {
  /// Creates an activity row for [row].
  const new({super.key, required this.row, required this.onTap});

  /// Activity row read model.
  final ActivityFeedRowData row;

  /// Called when the row is tapped to deep-link into the group/expense.
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final tone = activityAvatarTone(row.actorAvatarColor);
    final amount = row.amountText;
    final sub = row.subText;
    final showRight = amount != null || sub != null;
    final subColor = switch (row.subTone) {
      ActivitySubTone.positive => TeiloColors.acid,
      ActivitySubTone.negative => TeiloColors.rose,
      ActivitySubTone.pending => TeiloColors.signal,
      ActivitySubTone.neutral => TeiloColors.faint,
    };
    final semanticParts = <String>[
      row.primaryText,
      row.metaText,
      ?amount,
      ?sub,
    ];
    return TeiloInteractive(
      onTap: onTap,
      semanticLabel: semanticParts.join(', '),
      pressedScale: TeiloComponentMetrics.pressedScaleTile,
      borderRadius: TeiloBorders.all(TeiloRadii.xl),
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: TeiloSpacing.listRowHorizontal,
          vertical: TeiloSpacing.listRowVertical,
        ),
        child: Row(
          children: <Widget>[
            TeiloAvatar(row.actorInitials, tone, size: TeiloSizes.avatarSmall),
            const SizedBox(width: TeiloSpacing.x6),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  Text(
                    row.primaryText,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TeiloTypography.bodyTileTitle,
                  ),
                  const SizedBox(height: TeiloSpacing.x1),
                  Text(
                    row.metaText.toUpperCase(),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TeiloTypography.labelMonoSmall,
                  ),
                ],
              ),
            ),
            if (showRight) ...<Widget>[
              const SizedBox(width: TeiloSpacing.x6),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                mainAxisSize: MainAxisSize.min,
                children: <Widget>[
                  if (amount != null)
                    Text(amount, maxLines: 1, style: TeiloTypography.rowAmount),
                  if (amount != null && sub != null)
                    const SizedBox(height: TeiloSpacing.x1),
                  if (sub != null)
                    Row(
                      mainAxisSize: MainAxisSize.min,
                      children: <Widget>[
                        if (row.pending) ...<Widget>[
                          const _PendingDot(),
                          const SizedBox(width: TeiloSpacing.x2),
                        ],
                        Text(
                          sub.toUpperCase(),
                          maxLines: 1,
                          style: TeiloTypography.labelMonoSmall.copyWith(
                            color: subColor,
                          ),
                        ),
                      ],
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _PendingDot extends StatefulWidget {
  const new();

  @override
  State<_PendingDot> createState() => _PendingDotState();
}

class _PendingDotState extends State<_PendingDot>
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
    if (_reduced) {
      _controller
        ..stop()
        ..value = 0;
      return;
    }
    if (!_configured) {
      _configured = true;
      _controller
        ..duration = motion.pulse
        ..repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dot = Container(
      width: TeiloComponentMetrics.dotSize,
      height: TeiloComponentMetrics.dotSize,
      decoration: const BoxDecoration(
        shape: BoxShape.circle,
        color: TeiloColors.signal,
      ),
    );
    if (_reduced) {
      return dot;
    }
    return FadeTransition(
      opacity: _controller.drive(
        Tween<double>(begin: 1, end: TeiloAlphas.pulseOpacity),
      ),
      child: dot,
    );
  }
}
