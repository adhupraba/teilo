import 'package:lucide_icons_flutter/lucide_icons.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/teilo_tile.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// 46 px search bar with live filtering and a clear button when non-empty.
class TeiloSearch extends StatelessWidget {
  /// Creates a [TeiloSearch] instance.
  const new(
    this.controller, {
    super.key,
    this.placeholder,
    this.onChanged,
    this.clearSemanticLabel,
  });

  /// Caller-owned text controller.
  final TextEditingController controller;

  /// Placeholder hint shown while empty.
  final String? placeholder;

  /// Called with the current query when text or clear changes it.
  final ValueChanged<String>? onChanged;

  /// Optional accessibility label for the clear button.
  final String? clearSemanticLabel;

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context);
    const valueStyle = TeiloTypography.searchValue;
    const hintStyle = TeiloTypography.searchPlaceholder;
    final clearLabel = clearSemanticLabel ?? l10n?.clearSearch ?? '';

    return ValueListenableBuilder<TextEditingValue>(
      valueListenable: controller,
      builder: (context, value, _) {
        final hasText = value.text.isNotEmpty;
        final bar = SizedBox(
          height: TeiloSizes.minTouchTarget,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: TeiloColors.panel,
              borderRadius: TeiloBorders.all(TeiloRadii.search),
              border: Border.all(color: TeiloColors.lineHairline),
            ),
            child: Row(
              children: [
                const SizedBox(width: TeiloSpacing.x7),
                const Icon(
                  LucideIcons.search,
                  size: TeiloSizes.iconSmall,
                  color: TeiloColors.faint,
                ),
                const SizedBox(width: TeiloSpacing.x5),
                Expanded(
                  child: Material(
                    type: MaterialType.transparency,
                    child: TextField(
                      controller: controller,
                      onChanged: onChanged,
                      style: valueStyle,
                      cursorColor: TeiloColors.signal,
                      decoration: InputDecoration.collapsed(
                        hintText: placeholder,
                        hintStyle: hintStyle,
                      ),
                    ),
                  ),
                ),
                if (hasText)
                  SizedBox.square(
                    dimension: TeiloSizes.minTouchTarget,
                    child: TeiloInteractive(
                      key: const Key('teilo-search-clear'),
                      semanticLabel: clearLabel,
                      borderRadius: TeiloBorders.all(TeiloRadii.pill),
                      pressedScale: TeiloComponentMetrics.pressedScaleSearch,
                      minWidth: TeiloSizes.minTouchTarget,
                      minHeight: TeiloSizes.minTouchTarget,
                      onTap: () {
                        controller.clear();
                        onChanged?.call('');
                      },
                      child: const Center(
                        child: Icon(
                          LucideIcons.x,
                          size: TeiloSizes.iconSmall,
                          color: TeiloColors.faint,
                        ),
                      ),
                    ),
                  )
                else
                  const SizedBox(width: TeiloSpacing.x7),
              ],
            ),
          ),
        );

        return Semantics(
          label: placeholder,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              minHeight: TeiloSizes.minTouchTarget,
            ),
            child: Align(widthFactor: 1, heightFactor: 1, child: bar),
          ),
        );
      },
    );
  }
}
