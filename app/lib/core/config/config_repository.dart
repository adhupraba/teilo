import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:teilo/core/api/failures.dart';
import 'package:teilo/core/config/cached_config.dart';
import 'package:teilo/core/database/app_database.dart';
import 'package:teilo/core/database/daos/config_dao.dart';
import 'package:teilo/core/database/daos/local_meta_dao.dart';
import 'package:teilo/core/database/providers.dart';
import 'package:teilo/core/time/clock.dart';
import 'package:teilo/core/time/operational_timings.dart';
import 'package:teilo/core/time/system_clock.dart';

/// Fetches and caches public server configuration from `GET /v1/config`.
///
/// Requests use a plain unauthenticated Dio client and cached JSON is keyed by
/// the normalized server URL so switching servers never reuses stale auth
/// configuration. Network failures fall back to a matching cached config with
/// [ServerConfig.stale] set.
class ConfigRepository {
  /// Creates a config repository.
  new({
    required this._configDao,
    required this._localMetaDao,
    Dio? dio,
    HttpClientAdapter? adapter,
    TeiloClock? clock,
  }) : _ownsDio = dio == null,
       _clock = clock ?? const SystemClock(),
       _dio = dio ?? _createDio() {
    if (dio == null && adapter != null) {
      _dio.httpClientAdapter = adapter;
    }
  }

  final ConfigDao _configDao;
  final LocalMetaDao _localMetaDao;
  final Dio _dio;
  final bool _ownsDio;
  final TeiloClock _clock;

  static Dio _createDio() {
    return Dio(
      BaseOptions(
        connectTimeout: OperationalTimings.connectTimeout,
        sendTimeout: OperationalTimings.sendTimeout,
        receiveTimeout: OperationalTimings.receiveTimeout,
      ),
    );
  }

  /// Fetches and validates `/v1/config` for [serverUrl].
  ///
  /// On a transport, timeout or HTTP failure returns the cached config when it
  /// belongs to the same normalized server URL. Invalid config responses never
  /// fall back to stale cache and throw [InvalidConfigException].
  Future<ServerConfig> fetchConfig(Uri serverUrl) async {
    final normalized = normalizeServerUrl(serverUrl);
    final endpoint = Uri.parse('$normalized/v1/config');
    try {
      final response = await _dio.get<dynamic>(
        endpoint.toString(),
        options: Options(
          headers: <String, dynamic>{'Accept': 'application/json'},
        ),
      );
      final data = _decodeBody(response.data);
      final config = ServerConfig.fromJson(data);
      await _saveCache(normalized, data);
      return config;
    } on DioException catch (error) {
      final failure = mapDioException(error);
      final cached = await _readCached(normalized);
      if (cached != null) {
        return cached;
      }
      throw failure;
    } on InvalidConfigException {
      rethrow;
    } on FormatException {
      throw const InvalidConfigException();
    }
  }

  /// Reads the cached config for [serverUrl], if it belongs to that server.
  ///
  /// Returns a config with [ServerConfig.stale] set. Returns `null` when no
  /// cache exists, when the cache belongs to another server or when the cached
  /// body is unreadable.
  Future<ServerConfig?> readCachedConfig(Uri serverUrl) {
    final normalized = normalizeServerUrl(serverUrl);
    return _readCached(normalized);
  }

  /// Removes the cached config and its normalized server key.
  Future<void> clearCache() async {
    await _configDao.clear();
    await _localMetaDao.remove(LocalMetaKeys.cachedConfigServerUrl);
  }

  /// Closes the owned Dio client.
  void close() {
    if (_ownsDio) {
      _dio.close(force: true);
    }
  }

  Future<void> _saveCache(
    String normalizedServerUrl,
    Map<String, dynamic> data,
  ) async {
    await _configDao.save(json: jsonEncode(data), fetchedAt: _clock.now());
    await _localMetaDao.set(
      LocalMetaKeys.cachedConfigServerUrl,
      normalizedServerUrl,
    );
  }

  Future<ServerConfig?> _readCached(String normalizedServerUrl) async {
    try {
      final cachedServerUrl = await _localMetaDao.get(
        LocalMetaKeys.cachedConfigServerUrl,
      );
      if (cachedServerUrl != normalizedServerUrl) {
        return null;
      }
      final row = await _configDao.get();
      if (row == null) {
        return null;
      }
      final decoded = jsonDecode(row.json);
      if (decoded is! Map) {
        return null;
      }
      return ServerConfig.fromJson(
        Map<String, dynamic>.from(decoded),
        stale: true,
      );
    } on Object catch (error) {
      if (kDebugMode) {
        debugPrint('config: ignored unreadable cache (${error.runtimeType})');
      }
      return null;
    }
  }

  Map<String, dynamic> _decodeBody(Object? data) {
    if (data is Map<String, dynamic>) {
      return data;
    }
    if (data is Map) {
      return Map<String, dynamic>.from(data);
    }
    if (data is String && data.isNotEmpty) {
      final decoded = jsonDecode(data);
      if (decoded is Map<String, dynamic>) {
        return decoded;
      }
      if (decoded is Map) {
        return Map<String, dynamic>.from(decoded);
      }
    }
    throw const InvalidConfigException();
  }
}

/// Shares the config repository and closes its Dio client with the container.
final configRepositoryProvider = Provider<ConfigRepository>((ref) {
  final repository = ConfigRepository(
    configDao: ref.watch(configDaoProvider),
    localMetaDao: ref.watch(localMetaDaoProvider),
  );
  ref.onDispose(repository.close);
  return repository;
});
