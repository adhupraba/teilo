// ignore: unused_import
import 'package:intl/intl.dart' as intl;

import 'app_localizations.dart';

// ignore_for_file: type=lint

/// The translations for English (`en`).
class AppLocalizationsEn extends AppLocalizations {
  AppLocalizationsEn([String locale = 'en']) : super(locale);

  @override
  String get appTitle => 'Teilo';

  @override
  String get bootOpening => 'Opening ledger';

  @override
  String get done => 'Done';

  @override
  String get ok => 'OK';

  @override
  String get dismiss => 'Dismiss';

  @override
  String get clearSearch => 'Clear search';

  @override
  String get keypadCentsHint => 'Typed in cents · always exact';

  @override
  String get keypadWholeHint => 'Typed in yen · no decimals';

  @override
  String get keypadDelete => 'Delete';

  @override
  String get stepperDecrease => 'Decrease';

  @override
  String get stepperIncrease => 'Increase';
}
