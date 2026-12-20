import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/app/app.dart';
import 'package:teilo/l10n/generated/app_localizations.dart';

void main() {
  testWidgets('boots Teilo with English strings and no overflow', (
    tester,
  ) async {
    await tester.pumpWidget(
      const ProviderScope(
        child: TeiloApp(
          localizationsDelegates: AppLocalizations.localizationsDelegates,
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Teilo'), findsWidgets);
    expect(find.byKey(const Key('boot-surface')), findsOneWidget);
    expect(tester.takeException(), isNull);

    final app = tester.widget<MaterialApp>(find.byType(MaterialApp));
    expect(app.theme?.brightness, Brightness.dark);
    expect(app.theme?.useMaterial3, isTrue);

    final context = tester.element(find.byKey(const Key('boot-surface')));
    expect(app.onGenerateTitle?.call(context), 'Teilo');

    final l10n = AppLocalizations.of(context);
    expect(l10n, isNotNull);
    expect(l10n!.appTitle, 'Teilo');
    expect(l10n.bootOpening, 'Opening ledger');
    expect(find.text(l10n.bootOpening), findsOneWidget);
  });

  testWidgets('loads the synced currency fixture asset', (tester) async {
    final raw = await rootBundle.loadString('assets/fixtures/currencies.json');
    final doc = jsonDecode(raw) as Map<String, dynamic>;
    final currencies = (doc['currencies'] as List<dynamic>)
        .cast<Map<String, dynamic>>();
    final codes = currencies.map((currency) => currency['code']).toSet();

    expect(doc['cldr_version'], isNotEmpty);
    expect(codes, containsAll(<String>['EUR', 'JPY']));
    final jpy = currencies.firstWhere((currency) => currency['code'] == 'JPY');
    expect(jpy['exponent'], 0);
  });
}
