import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:flutter_test/flutter_test.dart';
import 'package:teilo/app/app.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/main.dart';

class _NoopBootController extends BootController {
  @override
  BootState build() => const BootState.readySignedOut();

  @override
  Future<void> boot() async {}
}

void main() {
  testWidgets('runTeilo boots the app with provider overrides', (tester) async {
    final overrides = <Override>[
      bootControllerProvider.overrideWith(_NoopBootController.new),
    ];

    await runTeilo(overrides: overrides);
    await tester.pump();

    expect(find.byType(TeiloApp), findsOneWidget);
    expect(tester.takeException(), isNull);
  });
}
