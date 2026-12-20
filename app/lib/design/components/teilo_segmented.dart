import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/components/teilo_tile.dart';
import 'package:teilo/design/tokens/tokens.dart';

/// Option entry for [TeiloSegmented].
class TeiloSegmentOption<T> {
  /// Creates a [TeiloSegmentOption] instance.
  const new({required this.value, required this.label});

  /// Value reported to [TeiloSegmented.onChanged] when selected.
  final T value;

  /// Label rendered uppercase in the segment.
  final String label;
}

/// Four/three/two-option segmented control with a spring signal thumb.
class TeiloSegmented<T> extends StatelessWidget {
  /// Creates a [TeiloSegmented] instance.
  const new(
    this.options,
    this.selected,
    this.onChanged, {
    super.key,
    this.columns,
  });

  /// Options in display order.
  final List<TeiloSegmentOption<T>> options;

  /// Currently selected value.
  final T selected;

  /// Called with the tapped option's value.
  final ValueChanged<T> onChanged;

  /// Number of columns; defaults to [options] length (single row).
  final int? columns;

  @override
  Widget build(BuildContext context) {
    if (options.isEmpty) {
      return const SizedBox.shrink();
    }
    final motion = TeiloMotion.resolve(context);
    final columnCount = columns ?? options.length;
    final safeColumns = columnCount < 1 ? options.length : columnCount;
    final rowCount = (options.length / safeColumns).ceil();
    final selectedIndex = options.indexWhere((o) => o.value == selected);
    final radius = TeiloBorders.all(TeiloRadii.lg);
    const pad = TeiloSpacing.x2;
    const rowHeight = TeiloSizes.minTouchTarget;

    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.hasBoundedWidth
            ? constraints.maxWidth
            : TeiloSizes.deviceWidth -
                  TeiloSpacing.screenHorizontal -
                  TeiloSpacing.screenHorizontal;
        final slotWidth = (width - pad - pad) / safeColumns;
        final selectedRow = selectedIndex < 0
            ? 0
            : selectedIndex ~/ safeColumns;
        final selectedCol = selectedIndex < 0 ? 0 : selectedIndex % safeColumns;

        final rows = <Widget>[];
        for (var row = 0; row < rowCount; row++) {
          final cells = <Widget>[];
          for (var col = 0; col < safeColumns; col++) {
            final index = row * safeColumns + col;
            if (index >= options.length) {
              cells.add(const Expanded(child: SizedBox(height: rowHeight)));
              continue;
            }
            final option = options[index];
            final isSelected = index == selectedIndex;
            cells.add(
              Expanded(
                child: TeiloInteractive(
                  onTap: () => onChanged(option.value),
                  semanticLabel: option.label,
                  selected: isSelected,
                  borderRadius: TeiloBorders.all(TeiloRadii.md),
                  pressedScale: TeiloComponentMetrics.pressedScaleSegmented,
                  minHeight: rowHeight,
                  child: Center(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(
                        horizontal: TeiloSpacing.x2,
                      ),
                      child: FittedBox(
                        fit: BoxFit.scaleDown,
                        child: Text(
                          option.label.toUpperCase(),
                          maxLines: 1,
                          softWrap: false,
                          style: TeiloTypography.segmentedLabel.copyWith(
                            color: isSelected
                                ? TeiloColors.ink
                                : TeiloColors.muted,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            );
          }
          rows.add(
            SizedBox(
              height: rowHeight,
              child: Row(children: cells),
            ),
          );
        }

        return SizedBox(
          height: rowHeight * rowCount,
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: TeiloColors.graphite,
              borderRadius: radius,
              border: Border.all(color: TeiloColors.lineHairline),
            ),
            child: ClipRRect(
              borderRadius: radius,
              child: Stack(
                children: [
                  if (selectedIndex >= 0)
                    AnimatedPositioned(
                      key: const Key('teilo-segment-thumb'),
                      duration: motion.pop,
                      curve: motion.springCurve,
                      left: pad + selectedCol * slotWidth,
                      top: pad + selectedRow * rowHeight,
                      width: slotWidth,
                      height: rowHeight - pad - pad,
                      child: DecoratedBox(
                        decoration: BoxDecoration(
                          color: TeiloColors.signal,
                          borderRadius: TeiloBorders.all(TeiloRadii.md),
                          boxShadow: <BoxShadow>[
                            BoxShadow(
                              color: TeiloColors.signal.withValues(
                                alpha: TeiloAlphas.shadowStrong,
                              ),
                              offset: const Offset(
                                0,
                                TeiloComponentMetrics
                                    .segmentedThumbShadowOffsetY,
                              ),
                              blurRadius: TeiloComponentMetrics
                                  .segmentedThumbShadowBlur,
                              spreadRadius: TeiloComponentMetrics
                                  .segmentedThumbShadowSpread,
                            ),
                          ],
                        ),
                      ),
                    ),
                  Column(children: rows),
                ],
              ),
            ),
          ),
        );
      },
    );
  }
}
