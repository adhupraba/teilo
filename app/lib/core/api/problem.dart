import 'package:freezed_annotation/freezed_annotation.dart';

part 'problem.freezed.dart';
part 'problem.g.dart';

/// Generic field-level validation message on a problem response.
@freezed
abstract class ErrorField with _$ErrorField {
  /// Creates an error field entry.
  const factory({required String field, required String message}) = _ErrorField;

  /// Parses an error field entry from JSON.
  factory fromJson(Map<String, dynamic> json) => _$ErrorFieldFromJson(json);
}

/// RFC 9457 problem details returned as `application/problem+json`.
///
/// It carries only generic type/title/status/code/detail fields, optional
/// field errors and optional conflict metadata. Resource fields, entity
/// payloads, display names, descriptions and amounts are never included.
@freezed
abstract class Problem with _$Problem {
  /// Creates a problem detail object.
  const factory({
    required String type,
    required String title,
    required int status,
    required String code,
    String? detail,
    List<ErrorField>? errors,
    @JsonKey(name: 'actor_id') String? actorId,
    @JsonKey(name: 'current_version') int? currentVersion,
    @JsonKey(name: 'current_deleted') bool? currentDeleted,
  }) = _Problem;

  /// Parses a problem detail object from JSON.
  factory fromJson(Map<String, dynamic> json) => _$ProblemFromJson(json);
}
