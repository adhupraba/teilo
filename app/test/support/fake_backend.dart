import 'dart:async';
import 'dart:io';

import 'package:drift/native.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_riverpod/misc.dart' show Override, ProviderListenable;
import 'package:teilo/core/api/api_client.dart';
import 'package:teilo/core/api/dio_client.dart';
import 'package:teilo/core/auth/auth_controller.dart';
import 'package:teilo/core/auth/auth_gateway.dart';
import 'package:teilo/core/auth/secure_session_store.dart';
import 'package:teilo/core/auth/supabase_auth_gateway.dart';
import 'package:teilo/core/config/boot_controller.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/sync/connectivity_gateway.dart';
import 'package:teilo/core/sync/sync_controller.dart';
import 'package:teilo/core/sync/sync_state.dart';

import 'fake_auth_gateway.dart';
import 'fake_clock.dart';
import 'fake_connectivity.dart';
import 'fake_secure_storage.dart';
import 'scripted_api_server.dart';

/// Waits until [condition] returns `true`, polling with short real delays.
///
/// Throws [TimeoutException] after [timeout] with [description] in the message.
/// Intended for async integration tests that talk to a real loopback server.
Future<void> waitFor(
  FutureOr<bool> Function() condition, {
  Duration timeout = const Duration(seconds: 5),
  String description = 'condition',
}) async {
  final deadline = DateTime.now().add(timeout);
  while (!await condition()) {
    if (DateTime.now().isAfter(deadline)) {
      throw TimeoutException('Timed out waiting for $description', timeout);
    }
    await Future<void>.delayed(const Duration(milliseconds: 5));
  }
}

/// Test backend wiring production boot, auth, sync, Drift, real Dio and
/// [ScriptedApiServer] with deterministic fake time and connectivity.
///
/// By default the database is in-memory. Set [useFileDatabase] to open a
/// temporary SQLite file that [restart] can close and reopen to simulate a
/// process restart while preserving local data.
class FakeBackend {
  new _({
    required this.server,
    required this.useFileDatabase,
    required this._extraOverrides,
  });

  /// Creates and starts an isolated fake backend.
  ///
  /// [restoredSession] seeds [FakeAuthGateway.restoredSession] for signed-in or
  /// signed-out boot. [configJson] overrides the scripted server `/v1/config`.
  /// [overrides] are applied last so individual tests can replace services.
  static Future<FakeBackend> start({
    bool useFileDatabase = false,
    bool initialOnline = true,
    AuthSession? restoredSession,
    Map<String, dynamic>? configJson,
    List<Override> overrides = const <Override>[],
    DateTime? initialTime,
  }) async {
    final server = await ScriptedApiServer.start(configJson: configJson);
    final backend = FakeBackend._(
      server: server,
      useFileDatabase: useFileDatabase,
      extraOverrides: overrides,
    );
    try {
      await backend._initialize(
        restoredSession: restoredSession,
        online: initialOnline,
        initialTime: initialTime ?? DateTime.utc(2026, 6, 1, 12),
      );
    } on Object {
      await backend.close();
      rethrow;
    }
    return backend;
  }

  /// Scripted loopback API server used by this backend.
  final ScriptedApiServer server;

  /// Whether the database is backed by a temporary SQLite file.
  final bool useFileDatabase;

  final List<Override> _extraOverrides;
  final List<DioClient> _dioClients = <DioClient>[];
  final List<void Function()> _subscriptionCleanups = <void Function()>[];
  Directory? _databaseDirectory;
  String? _databasePath;
  ProviderContainer? _container;
  late FakeClock _clock;
  late FakeConnectivity _connectivity;
  late FakeAuthGateway _authGateway;
  late AppDatabase _db;
  var _closed = false;

  /// Device unregisters attempted during sign-out, recorded instead of network.
  final List<({String baseUrl, String installationId, String accessToken})>
  deviceUnregisters =
      <({String baseUrl, String installationId, String accessToken})>[];

  /// Temporary SQLite file path when [useFileDatabase] is `true`.
  String? get databasePath => _databasePath;

  /// Deterministic clock and timer scheduler used by sync and Dio SSE.
  FakeClock get clock => _clock;

  /// Controllable connectivity gateway.
  FakeConnectivity get connectivity => _connectivity;

  /// Scripted auth gateway active for the current container.
  FakeAuthGateway get authGateway => _authGateway;

  /// Drift database for the current container.
  AppDatabase get db => _db;

  /// Riverpod container wiring the production core providers.
  ProviderContainer get container => _container!;

  /// Whether [close] has been called.
  bool get isClosed => _closed;

  /// Current boot state.
  BootState get bootState => container.read(bootControllerProvider);

  /// Current auth state.
  AuthState get authState => container.read(authControllerProvider);

  /// Current sync state.
  SyncState get syncState => container.read(syncControllerProvider);

  /// Runs the production boot sequence and waits for it to settle.
  Future<void> boot() {
    return container.read(bootControllerProvider.notifier).boot();
  }

  /// Triggers an interactive password sign-in through the scripted gateway.
  Future<void> signIn({
    String email = 'demo@example.com',
    String password = 'synthetic-password',
  }) {
    return _authGateway.signInWithPassword(email, password);
  }

  /// Requests a sync run and completes when the active/coalesced run settles.
  Future<void> syncNow() {
    return container.read(syncControllerProvider.notifier).syncNow();
  }

  /// Keeps an auto-dispose provider alive until this backend is closed.
  void keepAlive<T>(ProviderListenable<T> provider) {
    final subscription = container.listen<T>(provider, (previous, next) {});
    _subscriptionCleanups.add(subscription.close);
  }

  /// Simulates a process restart for a file-backed database.
  ///
  /// Disposes the current container, closes Dio clients, connectivity and the
  /// database, reopens the same SQLite file and builds a fresh container with
  /// the client, and restores the current session. Throws [StateError] when
  /// [useFileDatabase] is `false` or the backend is closed.
  Future<void> restart({bool boot = true}) async {
    if (_closed) {
      throw StateError('FakeBackend is closed.');
    }
    if (!useFileDatabase) {
      throw StateError('restart requires useFileDatabase: true.');
    }
    final session = _authGateway.currentSession ?? _authGateway.restoredSession;
    final online = _connectivity.currentOnline;
    final currentTime = _clock.now();
    await _disposeRuntime();
    await _initialize(
      restoredSession: session,
      online: online,
      initialTime: currentTime,
    );
    if (boot) {
      await this.boot();
    }
  }

  /// Disposes all runtime resources, closes the server and removes temp files.
  ///
  /// Idempotent.
  Future<void> close() async {
    if (_closed) {
      return;
    }
    _closed = true;
    await _disposeRuntime();
    await server.close();
    final directory = _databaseDirectory;
    _databaseDirectory = null;
    if (directory != null) {
      try {
        await directory.delete(recursive: true);
      } on Object {
        // Best-effort temp cleanup; the directory may already be gone.
      }
    }
  }

  Future<void> _initialize({
    required AuthSession? restoredSession,
    required bool online,
    required DateTime initialTime,
  }) async {
    _clock = FakeClock(initialTime: initialTime);
    _connectivity = FakeConnectivity(initialOnline: online);
    _authGateway = FakeAuthGateway(restoredSession: restoredSession);
    if (useFileDatabase) {
      if (_databaseDirectory == null) {
        _databaseDirectory = await Directory.systemTemp.createTemp(
          'teilo_fake_backend_',
        );
        _databasePath =
            '${_databaseDirectory!.path}${Platform.pathSeparator}teilo.sqlite';
      }
    }
    final executor = useFileDatabase
        ? NativeDatabase(File(_databasePath!))
        : NativeDatabase.memory();
    _db = AppDatabase.forTesting(executor);
    _createContainer();
  }

  void _createContainer() {
    final sessionStore = SecureSessionStore(storage: InMemorySecureStorage());
    final gatewayFactory = FakeAuthGatewayFactory(builder: (_) => _authGateway);
    final overrides = <Override>[
      appDatabaseProvider.overrideWithValue(_db),
      syncClockProvider.overrideWithValue(_clock),
      syncTimersProvider.overrideWithValue(_clock.timers),
      connectivityGatewayProvider.overrideWithValue(_connectivity),
      apiBaseUrlProvider.overrideWithValue(server.baseUrl),
      authGatewayFactoryProvider.overrideWithValue(gatewayFactory),
      secureSessionStoreProvider.overrideWithValue(sessionStore),
      apiClientFactoryProvider.overrideWithValue((
        baseUrl,
        tokenProvider,
        onSignOut,
      ) {
        final client = DioClient(
          baseUrl: baseUrl,
          tokenProvider: tokenProvider,
          onSignOut: onSignOut,
          clock: _clock,
          timers: _clock.timers,
          debugLogging: false,
        );
        _dioClients.add(client);
        return DioApiClient(client);
      }),
      deviceUnregistererProvider.overrideWithValue(({
        required baseUrl,
        required installationId,
        required accessToken,
      }) async {
        deviceUnregisters.add((
          baseUrl: baseUrl,
          installationId: installationId,
          accessToken: accessToken,
        ));
      }),
      ..._extraOverrides,
    ];
    _container = ProviderContainer(overrides: overrides);
  }

  Future<void> _disposeRuntime() async {
    final cleanups = List<void Function()>.of(_subscriptionCleanups);
    _subscriptionCleanups.clear();
    for (final cleanup in cleanups) {
      cleanup();
    }
    final container = _container;
    _container = null;
    container?.dispose();
    for (var i = 0; i < 4; i++) {
      await Future<void>.delayed(Duration.zero);
    }
    for (final client in _dioClients) {
      client.dio.close(force: true);
    }
    _dioClients.clear();
    if (!_connectivity.disposed) {
      await _connectivity.dispose();
    }
    if (!_authGateway.isDisposed) {
      await _authGateway.dispose();
    }
    await _db.close();
  }
}

/// Runs [body] with a started [FakeBackend] and always closes it afterwards.
///
/// [runWithFakeBackend] sets up temp/in-memory Drift, [FakeAuthGateway] backed
/// by the scripted server config, and the production `SyncController` with fake
/// timers/clock. When [boot] is `true` the boot sequence runs before [body].
Future<T> runWithFakeBackend<T>(
  Future<T> Function(FakeBackend backend) body, {
  bool useFileDatabase = false,
  bool initialOnline = true,
  AuthSession? restoredSession,
  Map<String, dynamic>? configJson,
  List<Override> overrides = const <Override>[],
  bool boot = false,
  DateTime? initialTime,
}) async {
  final backend = await FakeBackend.start(
    useFileDatabase: useFileDatabase,
    initialOnline: initialOnline,
    restoredSession: restoredSession,
    configJson: configJson,
    overrides: overrides,
    initialTime: initialTime,
  );
  try {
    if (boot) {
      await backend.boot();
    }
    return await body(backend);
  } finally {
    await backend.close();
  }
}
