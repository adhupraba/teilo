import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';
import 'package:teilo/design/tokens/tokens.dart';

/// Wraps a component under test in a dark scaffold for widget tests.
Widget componentHost(
  Widget child, {
  bool expand = false,
  double? width,
  Alignment alignment = Alignment.center,
}) {
  if (expand) {
    return Scaffold(
      backgroundColor: TeiloColors.graphite,
      body: SizedBox.expand(child: child),
    );
  }
  final content = width == null ? child : SizedBox(width: width, child: child);
  return Scaffold(
    backgroundColor: TeiloColors.graphite,
    body: SingleChildScrollView(
      padding: const EdgeInsets.all(16),
      child: Align(alignment: alignment, child: content),
    ),
  );
}

/// Wraps a golden preview in the graphite stage with padding.
Widget goldenStage(Widget child, {Alignment alignment = Alignment.center}) {
  return ColoredBox(
    color: TeiloColors.graphite,
    child: Align(
      alignment: alignment,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(16),
        child: child,
      ),
    ),
  );
}

/// Sets the test view to the 390×844 reference phone frame and resets on exit.
void usePhoneSurface(WidgetTester tester) {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = const Size(390, 844);
  addTearDown(() {
    tester.view.resetPhysicalSize();
    tester.view.resetDevicePixelRatio();
  });
}
