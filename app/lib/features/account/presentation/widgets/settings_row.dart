import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/features/groups/presentation/widgets/icon_colour_picker.dart'
    show groupMonogramFor;
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Resolves the deterministic avatar tone for an [avatarColor] index.
TeiloTone profileAvatarTone(int? avatarColor) {
  if (avatarColor == null) {
    return TeiloTone.sig;
  }
  const tones = TeiloIcons.avatarTones;
  return tones[(avatarColor % tones.length + tones.length) % tones.length];
}

/// Returns a deterministic avatar colour index in `0..4` for [userId].
int deterministicAvatarColor(String userId) {
  if (userId.isEmpty) {
    return 0;
  }
  var hash = 0;
  for (final unit in userId.codeUnits) {
    hash = (hash * 31 + unit) & 0x7fffffff;
  }
  return hash % TeiloIcons.avatarTones.length;
}

/// Computes initials for [displayName], falling back to [fallback].
String profileInitials(String displayName, {String fallback = '?'}) {
  return groupMonogramFor(displayName, fallback: fallback);
}

/// Rounded code tile holding a row icon in the neutral panel2 surface.
class SettingsIconTile extends StatelessWidget {
  /// Creates a neutral row icon tile.
  const new(this.icon, {super.key, this.color = TeiloColors.muted});

  /// Lucide glyph shown inside the tile.
  final IconData icon;

  /// Glyph colour.
  final Color color;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: TeiloSizes.categoryTile,
      height: TeiloSizes.categoryTile,
      decoration: BoxDecoration(
        color: TeiloColors.panel2,
        borderRadius: TeiloBorders.all(TeiloRadii.categoryTile),
        border: Border.all(color: TeiloColors.lineHairline),
      ),
      alignment: Alignment.center,
      child: Icon(icon, size: TeiloSizes.iconSmall, color: color),
    );
  }
}

/// Rounded list container with hairline dividers between rows.
class SettingsRowsTile extends StatelessWidget {
  /// Creates a tile list around [children].
  const new({super.key, required this.children});

  /// Rows rendered in visual order.
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return TeiloTile(
      borderRadius: TeiloRadii.xl,
      child: ClipRRect(
        borderRadius: TeiloBorders.all(TeiloRadii.xl),
        child: Column(
          children: <Widget>[
            for (var index = 0; index < children.length; index++) ...<Widget>[
              if (index > 0)
                Container(
                  height: TeiloSizes.focusRing / TeiloSizes.focusRing,
                  color: TeiloColors.lineHairline,
                ),
              children[index],
            ],
          ],
        ),
      ),
    );
  }
}

/// Account list row with optional leading tile, animated subtitle and chevron.
class SettingsRow extends StatelessWidget {
  /// Creates a settings row.
  const new({
    super.key,
    required this.title,
    required this.subtitle,
    this.onTap,
    this.leading,
    this.trailing,
    this.showChevron = true,
    this.danger = false,
    this.subtitleSwitcherKey,
    this.semanticLabel,
  });

  /// Row title.
  final String title;

  /// Row subtitle, rendered uppercase mono and cross-faded when it changes.
  final String subtitle;

  /// Optional tap callback; row is still focusable when null.
  final VoidCallback? onTap;

  /// Optional leading icon/tile widget.
  final Widget? leading;

  /// Optional trailing widget replacing the default chevron.
  final Widget? trailing;

  /// Whether to show the trailing chevron when [trailing] is null.
  final bool showChevron;

  /// Whether the title uses the rose destructive colour.
  final bool danger;

  /// Optional key applied to the subtitle [AnimatedSwitcher].
  final Key? subtitleSwitcherKey;

  /// Optional accessibility label override.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final motion = TeiloMotion.resolve(context);
    final subtitleWidget = AnimatedSwitcher(
      key: subtitleSwitcherKey,
      duration: motion.emphasized,
      child: Text(
        subtitle.toUpperCase(),
        key: ValueKey<String>(subtitle),
        maxLines: 2,
        overflow: TextOverflow.ellipsis,
        style: TeiloTypography.labelMonoSmall,
      ),
    );
    final content = Padding(
      padding: const EdgeInsets.symmetric(
        horizontal: TeiloSpacing.listRowHorizontal,
        vertical: TeiloSpacing.listRowVertical,
      ),
      child: Row(
        children: <Widget>[
          if (leading != null) ...<Widget>[
            leading!,
            const SizedBox(width: TeiloSpacing.x6),
          ],
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisSize: MainAxisSize.min,
              children: <Widget>[
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TeiloTypography.bodyTileTitle.copyWith(
                    color: danger ? TeiloColors.rose : TeiloColors.paper,
                  ),
                ),
                const SizedBox(height: TeiloSpacing.x1),
                subtitleWidget,
              ],
            ),
          ),
          if (trailing != null) ...<Widget>[
            const SizedBox(width: TeiloSpacing.x4),
            trailing!,
          ] else if (showChevron) ...<Widget>[
            const SizedBox(width: TeiloSpacing.x4),
            const Icon(
              LucideIcons.chevronRight,
              size: TeiloSizes.iconSmall,
              color: TeiloColors.faint,
            ),
          ],
        ],
      ),
    );
    return TeiloInteractive(
      onTap: onTap,
      semanticLabel: semanticLabel ?? l10n.settingsRowAria(title, subtitle),
      borderRadius: TeiloBorders.all(TeiloRadii.xl),
      pressedScale: TeiloComponentMetrics.pressedScaleTile,
      minHeight: TeiloSizes.minTouchTarget,
      child: content,
    );
  }
}

/// Whole-row tappable toggle with label, subtitle, optional leading widget and
/// accessible switch semantics.
class SettingsToggleRow extends StatelessWidget {
  /// Creates a toggle row.
  const new({
    super.key,
    required this.title,
    required this.subtitle,
    required this.value,
    required this.onChanged,
    this.leading,
    this.semanticLabel,
  });

  /// Row title.
  final String title;

  /// Row subtitle rendered uppercase mono.
  final String subtitle;

  /// Current toggle value.
  final bool value;

  /// Called with the inverted value when activated.
  final ValueChanged<bool> onChanged;

  /// Optional leading tile widget.
  final Widget? leading;

  /// Optional accessibility label override.
  final String? semanticLabel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    return TeiloInteractive(
      onTap: () => onChanged(!value),
      button: false,
      toggled: value,
      semanticLabel: semanticLabel ?? l10n.settingsRowAria(title, subtitle),
      borderRadius: TeiloBorders.all(TeiloRadii.xl),
      pressedScale: TeiloComponentMetrics.pressedScaleTile,
      minHeight: TeiloSizes.minTouchTarget,
      child: Padding(
        padding: const EdgeInsets.symmetric(
          horizontal: TeiloSpacing.listRowHorizontal,
          vertical: TeiloSpacing.listRowVertical,
        ),
        child: Row(
          children: <Widget>[
            if (leading != null) ...<Widget>[
              leading!,
              const SizedBox(width: TeiloSpacing.x6),
            ],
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
                  Text(
                    subtitle.toUpperCase(),
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: TeiloTypography.labelMonoSmall,
                  ),
                ],
              ),
            ),
            const SizedBox(width: TeiloSpacing.x6),
            ExcludeSemantics(
              child: IgnorePointer(child: TeiloToggle(value, (_) {})),
            ),
          ],
        ),
      ),
    );
  }
}
