import 'package:flutter_test/flutter_test.dart';
import 'package:patrol/patrol.dart';
import 'package:teilo/app/app.dart';

void main() {
  patrolTest('app smoke placeholder', ($) async {
    await $.pumpWidgetAndSettle(const TeiloApp());
    expect(find.text('Teilo'), findsWidgets);
  });
}
