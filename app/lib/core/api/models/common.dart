import 'package:freezed_annotation/freezed_annotation.dart';

part 'common.freezed.dart';
part 'common.g.dart';

/// Tombstone returned when a synced entity is soft deleted.
@freezed
abstract class DeletedEntity with _$DeletedEntity {
  /// Creates a deleted entity tombstone.
  const factory({
    required String id,
    required bool deleted,
    required int version,
  }) = _DeletedEntity;

  /// Parses a deleted entity tombstone from JSON.
  factory fromJson(Map<String, dynamic> json) => _$DeletedEntityFromJson(json);
}
