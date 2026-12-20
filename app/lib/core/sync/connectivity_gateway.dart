import 'package:connectivity_plus/connectivity_plus.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Network reachability abstraction consumed by the sync controller.
abstract interface class ConnectivityGateway {
  /// Emits connectivity changes; `true` means at least one network transport
  /// is available.
  Stream<bool> get online;

  /// Checks whether any network transport is currently available.
  Future<bool> isOnline();
}

/// Production [ConnectivityGateway] backed by `connectivity_plus`.
class ConnectivityPlusGateway implements ConnectivityGateway {
  /// Creates a gateway over the singleton [Connectivity] plugin by default.
  new({Connectivity? connectivity})
    : _connectivity = connectivity ?? Connectivity();

  final Connectivity _connectivity;

  @override
  Stream<bool> get online =>
      _connectivity.onConnectivityChanged.map(_hasConnection);

  @override
  Future<bool> isOnline() async {
    return _hasConnection(await _connectivity.checkConnectivity());
  }

  bool _hasConnection(List<ConnectivityResult> results) {
    return results.isNotEmpty && !results.contains(ConnectivityResult.none);
  }
}

/// Provides the production connectivity gateway.
final connectivityGatewayProvider = Provider<ConnectivityGateway>((ref) {
  return ConnectivityPlusGateway();
});
