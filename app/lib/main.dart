import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override;
import 'package:teilo/app/app.dart';
import 'package:teilo/core/config/boot_controller.dart';

/// Runs the Teilo app with optional Riverpod [overrides] for tests.
Future<void> runTeilo({List<Override> overrides = const <Override>[]}) async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(ProviderScope(overrides: overrides, child: const _BootLoader()));
}

void main() {
  unawaited(runTeilo());
}

class _BootLoader extends ConsumerStatefulWidget {
  const new();

  @override
  ConsumerState<_BootLoader> createState() => _BootLoaderState();
}

class _BootLoaderState extends ConsumerState<_BootLoader> {
  @override
  void initState() {
    super.initState();
    unawaited(ref.read(bootControllerProvider.notifier).boot());
  }

  @override
  Widget build(BuildContext context) {
    return const TeiloApp();
  }
}
