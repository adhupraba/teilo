import 'package:uuid/uuid.dart';

/// Canonical UUIDv7 idempotency key sent in the `Idempotency-Key` header.
typedef IdempotencyKey = String;

/// Mutation attempt context carrying the idempotency key to send.
///
/// The outbox passes its attempt snapshot's key through [MutationContext] so
/// retries reuse the exact key of the first attempt.
class MutationContext {
  /// Creates a mutation context.
  const new({required this.idempotencyKey});

  /// Idempotency key for this mutation attempt.
  final IdempotencyKey idempotencyKey;
}

const Uuid _uuid = Uuid();

/// Generates a fresh UUIDv7 idempotency key.
IdempotencyKey generateIdempotencyKey() => _uuid.v7();

/// Picks the idempotency key for a mutation call.
///
/// Precedence: [context], then [idempotencyKey], otherwise a fresh UUIDv7.
IdempotencyKey resolveIdempotencyKey({
  IdempotencyKey? idempotencyKey,
  MutationContext? context,
}) {
  return context?.idempotencyKey ?? idempotencyKey ?? generateIdempotencyKey();
}
