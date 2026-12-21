import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/core/money/money.dart';
import 'package:teilo/core/money/money_formatter.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/motion/flash.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/groups/data/group_detail_repository.dart';
import 'package:teilo/features/groups/presentation/widgets/icon_colour_picker.dart';
import 'package:teilo/features/settle/data/settle_repository.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Deterministic avatar tone for a cached [profile].
TeiloTone settleAvatarTone(Profile? profile, {int fallbackIndex = 0}) {
  const tones = TeiloIcons.avatarTones;
  final index = profile?.avatarColor ?? fallbackIndex;
  return tones[(index % tones.length + tones.length) % tones.length];
}

/// Display initials for [userId], preferring the cached profile's name.
String settleInitials({
  required String userId,
  required String currentUserId,
  required Map<String, Profile> profiles,
  required AppLocalizations l10n,
}) {
  final profile = profiles[userId];
  final raw = profile != null && profile.displayName.isNotEmpty
      ? profile.displayName
      : resolveMemberName(
          userId: userId,
          currentUserId: currentUserId,
          profiles: profiles,
          l10n: l10n,
        );
  return groupMonogramFor(raw, fallback: '?');
}

/// Localized member name for settlement UI, with viewer fallbacks.
String settleMemberName({
  required String userId,
  required String currentUserId,
  required Map<String, Profile> profiles,
  required AppLocalizations l10n,
  bool lower = false,
}) {
  return resolveMemberName(
    userId: userId,
    currentUserId: currentUserId,
    profiles: profiles,
    l10n: l10n,
    lower: lower,
  );
}

/// Avatar for a settlement party using deterministic profile tone.
class SettlementPartyAvatar extends StatelessWidget {
  /// Creates a party avatar.
  const new({
    super.key,
    required this.userId,
    required this.profiles,
    required this.currentUserId,
    this.fallbackIndex = 0,
    this.size = TeiloSizes.avatar,
  });

  /// Party user id.
  final String userId;

  /// Cached profiles.
  final Map<String, Profile> profiles;

  /// Signed-in user id.
  final String currentUserId;

  /// Fallback tone index when the profile is missing.
  final int fallbackIndex;

  /// Avatar size token.
  final double size;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final profile = profiles[userId];
    return TeiloAvatar(
      settleInitials(
        userId: userId,
        currentUserId: currentUserId,
        profiles: profiles,
        l10n: l10n,
      ),
      settleAvatarTone(profile, fallbackIndex: fallbackIndex),
      size: size,
    );
  }
}

/// Pulsing signal dot used before pending metadata.
class SettlementPendingDot extends StatefulWidget {
  /// Creates a pending dot.
  const new({super.key});

  @override
  State<SettlementPendingDot> createState() => _SettlementPendingDotState();
}

class _SettlementPendingDotState extends State<SettlementPendingDot>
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
      _configured = false;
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

/// One recorded settlement row in the Group detail Payments tab.
class SettlementRow extends StatelessWidget {
  /// Creates a settlement row.
  const new({
    super.key,
    required this.row,
    required this.currency,
    required this.profiles,
    required this.currentUserId,
    required this.now,
    required this.onTap,
    this.highlight = false,
    this.readOnly = false,
  });

  /// Payment row read model.
  final PaymentRowData row;

  /// Group currency metadata.
  final Currency currency;

  /// Cached profiles used to resolve names.
  final Map<String, Profile> profiles;

  /// Signed-in user id.
  final String currentUserId;

  /// Current local time used for date labels.
  final DateTime now;

  /// Called when the row is tapped in an active group.
  final VoidCallback? onTap;

  /// Whether the row plays the new/updated flash on mount.
  final bool highlight;

  /// Whether the group is read-only so the row cannot be opened.
  final bool readOnly;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final settlement = row.settlement;
    final fromName = settleMemberName(
      userId: settlement.fromUserId,
      currentUserId: currentUserId,
      profiles: profiles,
      l10n: l10n,
    );
    final toName = settleMemberName(
      userId: settlement.toUserId,
      currentUserId: currentUserId,
      profiles: profiles,
      l10n: l10n,
      lower: true,
    );
    final title = l10n.paymentsRowTitle(fromName, toName);
    final dateLabel = paymentDateLabel(
      rawDate: settlement.settlementDate,
      now: now,
      l10n: l10n,
    );
    final meta = l10n.paymentsRecordedMeta(dateLabel).toUpperCase();
    final amount = MoneyFormatter.format(
      Money(minorUnits: settlement.amountMinor.abs(), currency: currency),
      locale: 'en_US',
    );
    final pending = row.pending;
    final metaRow = Row(
      children: <Widget>[
        if (pending) ...<Widget>[
          const SettlementPendingDot(),
          const SizedBox(width: TeiloSpacing.x2),
          Text(
            l10n.syncingPrefix,
            style: TeiloTypography.labelMonoSmall.copyWith(
              color: TeiloColors.signal,
            ),
          ),
        ],
        Expanded(
          child: Text(
            meta,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: TeiloTypography.labelMonoSmall,
          ),
        ),
      ],
    );

    final content = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: TeiloSpacing.listRowHorizontal,
        vertical: TeiloSpacing.listRowVertical,
      ),
      child: Row(
        children: <Widget>[
          const TeiloCategoryTile('ST', TeiloTone.acid),
          const SizedBox(width: TeiloSpacing.x6),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TeiloTypography.bodyTileTitle,
                ),
                const SizedBox(height: TeiloSpacing.x1),
                metaRow,
              ],
            ),
          ),
          const SizedBox(width: TeiloSpacing.x6),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(amount, maxLines: 1, style: TeiloTypography.rowAmount),
              const SizedBox(height: TeiloSpacing.x1),
              Text(
                l10n.paymentsLabelPayment.toUpperCase(),
                maxLines: 1,
                style: TeiloTypography.labelMonoSmall.copyWith(
                  color: TeiloColors.acid,
                ),
              ),
            ],
          ),
        ],
      ),
    );

    return FlashOnChange(
      trigger:
          '${settlement.updatedAt.microsecondsSinceEpoch}:'
          '${settlement.settlementDate}:${settlement.amountMinor}:'
          '${settlement.fromUserId}:${settlement.toUserId}',
      highlight: highlight,
      borderRadius: TeiloBorders.all(TeiloRadii.xl),
      child: TeiloInteractive(
        onTap: readOnly ? null : onTap,
        enabled: !readOnly && onTap != null,
        semanticLabel: l10n.paymentsRowAria(
          title,
          pending ? '${l10n.syncingPrefix}$meta' : meta,
          amount,
        ),
        pressedScale: TeiloComponentMetrics.pressedScaleTile,
        borderRadius: TeiloBorders.all(TeiloRadii.xl),
        child: content,
      ),
    );
  }
}
