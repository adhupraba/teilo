import 'package:material_ui/material_ui.dart';
import 'package:teilo/core/money/currency.dart';
import 'package:teilo/design/components/components.dart';
import 'package:teilo/design/tokens/tokens.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

/// First-run common currency codes shown when the search field is empty.
const List<String> currencyPickerCommonCodes = <String>[
  'EUR',
  'GBP',
  'USD',
  'INR',
  'JPY',
  'CHF',
];

/// Searchable three-column ISO 4217 currency grid.
class CurrencyPicker extends StatefulWidget {
  /// Creates a currency picker over [catalog] with the selected [selected].
  const new({
    super.key,
    required this.catalog,
    required this.selected,
    required this.onSelected,
  });

  /// Bundled currency catalog.
  final CurrencyCatalog catalog;

  /// Currently selected ISO code, or null while defaults resolve.
  final String? selected;

  /// Called with the chosen ISO code.
  final ValueChanged<String> onSelected;

  @override
  State<CurrencyPicker> createState() => _CurrencyPickerState();
}

class _CurrencyPickerState extends State<CurrencyPicker> {
  final TextEditingController _searchController = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _searchController.dispose();
    super.dispose();
  }

  List<Currency> _visibleCurrencies() {
    final normalized = _query.trim().toLowerCase();
    if (normalized.isEmpty) {
      return <Currency>[
        for (final code in currencyPickerCommonCodes)
          if (widget.catalog.lookup(code) != null) widget.catalog.lookup(code)!,
      ];
    }
    return widget.catalog.currencies
        .where(
          (currency) =>
              currency.code.toLowerCase().contains(normalized) ||
              currency.name.toLowerCase().contains(normalized),
        )
        .toList();
  }

  @override
  Widget build(BuildContext context) {
    final l10n = AppLocalizations.of(context)!;
    final currencies = _visibleCurrencies();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        TeiloSearch(
          _searchController,
          key: const Key('currency-search'),
          placeholder: l10n.newGroupSearchCurrencies,
          onChanged: (value) {
            setState(() {
              _query = value;
            });
          },
        ),
        const SizedBox(height: TeiloSpacing.x5),
        if (currencies.isEmpty)
          Padding(
            padding: const EdgeInsets.symmetric(
              horizontal: TeiloSpacing.x1,
              vertical: TeiloSpacing.x11,
            ),
            child: Text(
              l10n.newGroupNoCurrencyMatches(_query.trim()),
              key: const Key('currency-no-match'),
              textAlign: TextAlign.center,
              style: TeiloTypography.emptyBody,
            ),
          )
        else
          _CurrencyRows(
            currencies: currencies,
            selected: widget.selected,
            onSelected: widget.onSelected,
          ),
      ],
    );
  }
}

class _CurrencyRows extends StatelessWidget {
  const new({
    required this.currencies,
    required this.selected,
    required this.onSelected,
  });

  final List<Currency> currencies;
  final String? selected;
  final ValueChanged<String> onSelected;

  @override
  Widget build(BuildContext context) {
    final rows = _chunk(currencies, 3);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        for (var rowIndex = 0; rowIndex < rows.length; rowIndex++) ...<Widget>[
          Row(
            children: <Widget>[
              for (var column = 0; column < 3; column++) ...<Widget>[
                if (column > 0) const SizedBox(width: TeiloSpacing.x4),
                Expanded(
                  child: column < rows[rowIndex].length
                      ? _CurrencyOption(
                          currency: rows[rowIndex][column],
                          selected: selected == rows[rowIndex][column].code,
                          onTap: () => onSelected(rows[rowIndex][column].code),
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

class _CurrencyOption extends StatelessWidget {
  const new({
    required this.currency,
    required this.selected,
    required this.onTap,
  });

  final Currency currency;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final motion = TeiloMotion.resolve(context);
    final foreground = selected ? TeiloColors.ink : TeiloColors.paper;
    final codeColor = selected ? TeiloColors.ink : TeiloColors.muted;
    return TeiloInteractive(
      key: Key('currency-option-${currency.code}'),
      onTap: onTap,
      semanticLabel: '${currency.code} ${currency.name}',
      selected: selected,
      borderRadius: TeiloBorders.all(TeiloRadii.lg),
      minWidth: TeiloSizes.minTouchTarget,
      minHeight: TeiloSizes.minTouchTarget,
      child: AnimatedContainer(
        duration: motion.quick,
        curve: motion.easeStandard,
        height: TeiloSizes.currencyKeyHeight,
        padding: const EdgeInsets.symmetric(horizontal: TeiloSpacing.x2),
        decoration: BoxDecoration(
          color: selected ? TeiloColors.signal : TeiloColors.panel,
          borderRadius: TeiloBorders.all(TeiloRadii.lg),
          border: Border.all(
            color: selected ? TeiloColors.signal : TeiloColors.lineHairline,
          ),
        ),
        alignment: Alignment.center,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                currency.symbol,
                maxLines: 1,
                style: TeiloTypography.currencySymbol.copyWith(
                  color: foreground,
                ),
              ),
            ),
            const SizedBox(height: TeiloSpacing.x1),
            Text(
              currency.code.toUpperCase(),
              maxLines: 1,
              style: TeiloTypography.currencyCode.copyWith(color: codeColor),
            ),
          ],
        ),
      ),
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
