import 'dart:convert';

import 'package:dio/dio.dart';
import 'package:teilo/core/api/problem.dart';
import 'package:teilo/core/time/operational_timings.dart';

export 'problem.dart';

/// Base type for every API failure surfaced to app code.
///
/// Each failure exposes a stable [messageKey] for UI localisation and a
/// generic, PII-free [message]. Server problem `detail`, request values and
/// resource fields are never copied into these strings.
sealed class ApiFailure implements Exception {
  /// Creates an API failure.
  const new();

  /// Stable localisation key for this failure.
  String get messageKey;

  /// Generic safe fallback message with no PII.
  String get message;
}

/// Offline or unreachable network transport failure.
class NetworkFailure extends ApiFailure {
  /// Creates a network failure.
  const new();

  @override
  String get messageKey => 'api.network';

  @override
  String get message => 'You appear to be offline.';
}

/// Request, send or receive timeout.
class TimeoutFailure extends ApiFailure {
  /// Creates a timeout failure.
  const new();

  @override
  String get messageKey => 'api.timeout';

  @override
  String get message => 'The request timed out.';
}

/// Version, uniqueness or membership conflict (HTTP 409).
class ConflictFailure extends ApiFailure {
  /// Creates a conflict failure.
  const new({
    required this.problem,
    this.currentVersion,
    this.currentDeleted,
    this.actorId,
  });

  /// Safe RFC 9457 problem details.
  final Problem problem;

  /// Current server version for a version conflict, when provided.
  final int? currentVersion;

  /// Whether the conflicting entity is soft-deleted, when provided.
  final bool? currentDeleted;

  /// Pseudonymous actor id associated with the conflict, when provided.
  final String? actorId;

  @override
  String get messageKey => 'api.conflict';

  @override
  String get message => 'This changed on another device.';
}

/// Semantic validation failure (HTTP 400, 413 or 422).
class ValidationFailure extends ApiFailure {
  /// Creates a validation failure.
  const new({required this.problem});

  /// Safe RFC 9457 problem details.
  final Problem problem;

  @override
  String get messageKey => 'api.validation';

  @override
  String get message => 'Some values need attention.';
}

/// Missing or invalid session after the single refresh attempt (HTTP 401).
class AuthFailure extends ApiFailure {
  /// Creates an auth failure.
  const new();

  @override
  String get messageKey => 'api.auth';

  @override
  String get message => 'Please sign in again.';
}

/// Resource not found or not visible to the caller (HTTP 404 not_found).
class NotFoundFailure extends ApiFailure {
  /// Creates a not-found failure.
  const new({required this.code});

  /// Stable machine code from the problem response.
  final String code;

  @override
  String get messageKey => 'api.not_found';

  @override
  String get message => 'This item is no longer available.';
}

/// Caller is not an active member of the group (HTTP 404 not_member).
class MemberFailure extends ApiFailure {
  /// Creates a member failure.
  const new();

  @override
  String get messageKey => 'api.not_member';

  @override
  String get message => 'You are no longer a member of this group.';
}

/// Sync cursor expired and a bootstrap is required (HTTP 410 cursor_expired).
class CursorExpiredFailure extends ApiFailure {
  /// Creates a cursor-expired failure.
  const new();

  @override
  String get messageKey => 'api.cursor_expired';

  @override
  String get message => 'Syncing from scratch.';
}

/// Rate limit exceeded (HTTP 429), optionally with a server retry delay.
class RateLimitedFailure extends ApiFailure {
  /// Creates a rate-limited failure.
  const new({this.retryAfter});

  /// Delay from the `Retry-After` header, when supplied.
  final Duration? retryAfter;

  @override
  String get messageKey => 'api.rate_limited';

  @override
  String get message => 'Too many requests. Try again shortly.';
}

/// Caller lacks permission for this action (HTTP 403).
class ForbiddenFailure extends ApiFailure {
  /// Creates a forbidden failure.
  const new();

  @override
  String get messageKey => 'api.forbidden';

  @override
  String get message => 'You do not have permission to do that.';
}

/// Entity already exists (`already_exists`).
class AlreadyExistsFailure extends ApiFailure {
  /// Creates an already-exists failure.
  const new();

  @override
  String get messageKey => 'api.already_exists';

  @override
  String get message => 'This already exists.';
}

/// Server-side failure (HTTP 5xx).
class ServerFailure extends ApiFailure {
  /// Creates a server failure.
  const new({this.statusCode});

  /// HTTP status code when available.
  final int? statusCode;

  @override
  String get messageKey => 'api.server';

  @override
  String get message => 'Something went wrong on the server.';
}

/// Unrecognised response, transport or cancellation failure.
class UnknownFailure extends ApiFailure {
  /// Creates an unknown failure.
  const new({this.statusCode});

  /// HTTP status code when available.
  final int? statusCode;

  @override
  String get messageKey => 'api.unknown';

  @override
  String get message => 'Something went wrong.';
}

/// Maps any [DioException] to a typed [ApiFailure].
ApiFailure mapDioException(DioException error) {
  final nested = error.error;
  if (nested is ApiFailure) {
    return nested;
  }
  switch (error.type) {
    case DioExceptionType.connectionTimeout:
    case DioExceptionType.sendTimeout:
    case DioExceptionType.receiveTimeout:
    case DioExceptionType.transformTimeout:
      return const TimeoutFailure();
    case DioExceptionType.connectionError:
      return const NetworkFailure();
    case DioExceptionType.badResponse:
      final response = error.response;
      final status = response?.statusCode;
      if (status == null) {
        return const UnknownFailure();
      }
      return failureFromProblem(
        statusCode: status,
        problem: parseProblem(response?.data),
        retryAfter: parseRetryAfter(response?.headers.value('retry-after')),
      );
    case DioExceptionType.cancel:
    case DioExceptionType.badCertificate:
    case DioExceptionType.unknown:
      return const UnknownFailure();
  }
}

/// Maps an HTTP error status and optional RFC 9457 [problem] to a failure.
ApiFailure failureFromProblem({
  required int statusCode,
  Problem? problem,
  Duration? retryAfter,
}) {
  final code = problem?.code;
  switch (statusCode) {
    case 400:
    case 413:
    case 422:
      return ValidationFailure(
        problem:
            problem ??
            _fallbackProblem(
              statusCode,
              'validation_error',
              'Validation failed',
            ),
      );
    case 401:
      return const AuthFailure();
    case 403:
      return const ForbiddenFailure();
    case 404:
      if (code == 'not_member') {
        return const MemberFailure();
      }
      return NotFoundFailure(code: code ?? 'not_found');
    case 409:
      if (code == 'already_exists') {
        return const AlreadyExistsFailure();
      }
      final resolved =
          problem ??
          _fallbackProblem(statusCode, 'conflict_version', 'Conflict');
      return ConflictFailure(
        problem: resolved,
        currentVersion: resolved.currentVersion,
        currentDeleted: resolved.currentDeleted,
        actorId: resolved.actorId,
      );
    case 410:
      if (code == 'cursor_expired') {
        return const CursorExpiredFailure();
      }
      return NotFoundFailure(code: code ?? 'not_found');
    case 429:
      return RateLimitedFailure(retryAfter: retryAfter);
    default:
      if (statusCode >= 500) {
        return ServerFailure(statusCode: statusCode);
      }
      return UnknownFailure(statusCode: statusCode);
  }
}

/// Parses RFC 9457 problem data from decoded maps or JSON text.
Problem? parseProblem(Object? data) {
  try {
    if (data is Problem) {
      return data;
    }
    if (data is Map<String, dynamic>) {
      return Problem.fromJson(data);
    }
    if (data is Map) {
      return Problem.fromJson(Map<String, dynamic>.from(data));
    }
    if (data is String && data.isNotEmpty) {
      final decoded = jsonDecode(data);
      if (decoded is Map<String, dynamic>) {
        return Problem.fromJson(decoded);
      }
      if (decoded is Map) {
        return Problem.fromJson(Map<String, dynamic>.from(decoded));
      }
    }
  } on Object {
    return null;
  }
  return null;
}

/// Parses an integer-seconds `Retry-After` header value.
Duration? parseRetryAfter(String? raw) {
  if (raw == null) {
    return null;
  }
  final seconds = int.tryParse(raw.trim());
  if (seconds == null || seconds < 0) {
    return null;
  }
  return OperationalTimings.durationFromSeconds(seconds);
}

Problem _fallbackProblem(int statusCode, String code, String title) {
  return Problem(
    type: 'about:blank',
    title: title,
    status: statusCode,
    code: code,
  );
}
