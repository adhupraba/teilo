import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// Curated group colour palette in server token index order (0..4).
const List<TeiloTone> groupPaletteTones = <TeiloTone>[
  TeiloTone.sig,
  TeiloTone.acid,
  TeiloTone.paper,
  TeiloTone.rose,
  TeiloTone.dim,
];

/// Resolves the group colour token index to a [TeiloTone].
TeiloTone groupToneForColor(int color) {
  if (color < 0 || color >= groupPaletteTones.length) {
    return TeiloTone.acid;
  }
  return groupPaletteTones[color];
}

/// Resolves a curated group icon key to its Lucide glyph, or null for Auto.
IconData? groupIconFor(String icon) {
  if (icon.isEmpty) {
    return null;
  }
  return TeiloIcons.groupGlyphs[icon];
}

/// Returns a 1–2 character alphanumeric monogram, or [fallback] when empty.
String groupMonogramFor(String name, {String fallback = ''}) {
  final words = <String>[];
  for (final raw in name.trim().split(RegExp(r'\s+'))) {
    final letters = raw.replaceAll(RegExp('[^A-Za-z0-9]'), '');
    if (letters.isNotEmpty) {
      words.add(letters);
    }
  }
  if (words.isEmpty) {
    return fallback;
  }
  if (words.length == 1) {
    final word = words.first;
    if (word.length >= 2) {
      return word.substring(0, 2).toUpperCase();
    }
    return word.toUpperCase();
  }
  return (words[0][0] + words[1][0]).toUpperCase();
}

/// Localised semantic label for an icon option key.
String groupIconLabel(AppLocalizations l10n, String icon) {
  return switch (icon) {
    '' => l10n.newGroupIconAuto,
    'plane' => l10n.newGroupIconPlane,
    'home' => l10n.newGroupIconHome,
    'food' => l10n.newGroupIconFood,
    'gift' => l10n.newGroupIconGift,
    'mountain' => l10n.newGroupIconMountain,
    'briefcase' => l10n.newGroupIconBriefcase,
    'heart' => l10n.newGroupIconHeart,
    'sparkles' => l10n.newGroupIconSparkles,
    _ => l10n.newGroupIconAuto,
  };
}

/// Localised semantic label for a colour swatch index.
String groupColourLabel(AppLocalizations l10n, int color) {
  return switch (color) {
    0 => l10n.newGroupColourSignal,
    1 => l10n.newGroupColourAcid,
    2 => l10n.newGroupColourPaper,
    3 => l10n.newGroupColourRose,
    4 => l10n.newGroupColourGraphite,
    _ => l10n.newGroupColourAcid,
  };
}

/// Curated icon grid: Auto monogram plus the eight group glyphs.
class GroupIconPicker extends StatelessWidget {
  /// Creates an icon grid for [icon] with [monogram] as the Auto preview.
  const new({
    super.key,
    required this.icon,
    required this.monogram,
    required this.onChanged,
    this.autoLabel,
  });

  /// Selected curated icon key, or empty for Auto.
  final String icon;

  /// Monogram shown on the Auto option.
  final String monogram;

  /// Called when an icon option is selected.
  final ValueChanged<String> onChanged;

  /// Optional semantic label override for the monogram/Auto option.
  final String? autoLabel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final options = <String>['', ...TeiloIcons.groupGlyphKeys];
    final rows = _chunk(options, 5);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (var rowIndex = 0; rowIndex < rows.length; rowIndex++) ...<Widget>[
          Row(
            children: <Widget>[
              for (var column = 0; column < 5; column++) ...<Widget>[
                if (column > 0) const SizedBox(width: TeiloSpacing.x4),
                Expanded(
                  child: column < rows[rowIndex].length
                      ? SizedBox(
                          height: TeiloSizes.iconOptionHeight,
                          child: _IconOption(
                            icon: rows[rowIndex][column],
                            monogram: monogram,
                            selected: icon == rows[rowIndex][column],
                            label: rows[rowIndex][column].isEmpty
                                ? autoLabel ?? groupIconLabel(l10n, '')
                                : groupIconLabel(l10n, rows[rowIndex][column]),
                            onTap: () => onChanged(rows[rowIndex][column]),
                          ),
                        )
                      : const SizedBox.shrink(),
                ),
              ],
            ],
          ),
          if (rowIndex < rows.length - 1)
            const SizedBox(height: TeiloSpacing.x4),
        ],
      ],
    );
  }
}

class _IconOption extends StatelessWidget {
  const new({
    required this.icon,
    required this.monogram,
    required this.selected,
    required this.label,
    required this.onTap,
  });

  final String icon;
  final String monogram;
  final bool selected;
  final String label;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    const radius = TeiloRadii.key;
    final glyph = groupIconFor(icon);
    final foreground = selected ? TeiloColors.paper : TeiloColors.muted;
    return TeiloInteractive(
      key: Key('icon-option-${icon.isEmpty ? 'auto' : icon}'),
      onTap: onTap,
      semanticLabel: label,
      selected: selected,
      borderRadius: TeiloBorders.all(radius),
      minWidth: TeiloSizes.minTouchTarget,
      minHeight: TeiloSizes.minTouchTarget,
      child: Container(
        height: TeiloSizes.iconOptionHeight,
        decoration: BoxDecoration(
          color: selected ? TeiloColors.signalTint12 : TeiloColors.panel,
          borderRadius: TeiloBorders.all(radius),
          border: Border.all(
            color: selected ? TeiloColors.signal : TeiloColors.lineHairline,
          ),
        ),
        alignment: Alignment.center,
        child: glyph != null
            ? Icon(glyph, size: TeiloSizes.iconRow, color: foreground)
            : Text(
                monogram.toUpperCase(),
                maxLines: 1,
                style: TeiloTypography.iconOptionMonogram.copyWith(
                  color: foreground,
                ),
              ),
      ),
    );
  }
}

/// Five-tone colour swatch row with selected ring and scale.
class GroupColourPicker extends StatelessWidget {
  /// Creates a colour swatch row for the selected token [color].
  const new({super.key, required this.color, required this.onChanged});

  /// Selected colour token index (0..4).
  final int color;

  /// Called when a colour swatch is selected.
  final ValueChanged<int> onChanged;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final motion = TeiloMotion.resolve(context);
    final transparent = TeiloColors.graphite.withValues(
      alpha: TeiloAlphas.none,
    );
    return Row(
      children: <Widget>[
        for (
          var index = 0;
          index < groupPaletteTones.length;
          index++
        ) ...<Widget>[
          if (index > 0) const SizedBox(width: TeiloSpacing.x6),
          TeiloInteractive(
            key: Key('colour-option-$index'),
            onTap: () => onChanged(index),
            semanticLabel: groupColourLabel(l10n, index),
            selected: index == color,
            borderRadius: TeiloBorders.all(TeiloRadii.key),
            minWidth: TeiloSizes.minTouchTarget,
            minHeight: TeiloSizes.minTouchTarget,
            child: AnimatedScale(
              scale: index == color
                  ? TeiloComponentMetrics.colourSwatchSelectedScale
                  : 1,
              duration: motion.quick,
              curve: motion.easeStandard,
              child: Container(
                width: TeiloSizes.colourSwatchSize,
                height: TeiloSizes.colourSwatchSize,
                decoration: BoxDecoration(
                  color: TeiloToneColors.fill(groupPaletteTones[index]),
                  borderRadius: TeiloBorders.all(TeiloRadii.key),
                  border: Border.all(
                    color: index == color ? TeiloColors.paper : transparent,
                    width: TeiloComponentMetrics.colourSwatchBorderWidth,
                  ),
                ),
              ),
            ),
          ),
        ],
      ],
    );
  }
}

/// Combined icon grid and colour swatches used by New group and settings.
class IconColourPicker extends StatelessWidget {
  /// Creates a combined icon and colour picker.
  const new({
    super.key,
    required this.icon,
    required this.color,
    required this.monogram,
    required this.onIconChanged,
    required this.onColorChanged,
  });

  /// Selected curated icon key, or empty for Auto/ monogram.
  final String icon;

  /// Selected colour token index (0..4).
  final int color;

  /// Monogram shown on the Auto icon option.
  final String monogram;

  /// Called when an icon option is selected.
  final ValueChanged<String> onIconChanged;

  /// Called when a colour swatch is selected.
  final ValueChanged<int> onColorChanged;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        GroupIconPicker(
          icon: icon,
          monogram: monogram,
          onChanged: onIconChanged,
        ),
        const SizedBox(height: TeiloSpacing.x6),
        GroupColourPicker(color: color, onChanged: onColorChanged),
      ],
    );
  }
}

List<List<T>> _chunk<T>(List<T> items, int size) {
  final chunks = <List<T>>[];
  for (var start = 0; start < items.length; start += size) {
    final end = start + size < items.length ? start + size : items.length;
    chunks.add(items.sublist(start, end));
  }
  return chunks;
}
