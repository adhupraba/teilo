import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:teilo/app/app.dart';
import 'package:teilo/core/push/push_service.dart';

/// Runs the Teilo app with optional Riverpod [overrides] for tests.
Future<void> runTeilo({List<Override> overrides = const <Override>[]}) async {
  WidgetsFlutterBinding.ensureInitialized();
  registerPushBackgroundHandler();
  runApp(ProviderScope(overrides: overrides, child: const TeiloApp()));
}

void main() {
  unawaited(runTeilo());
}
