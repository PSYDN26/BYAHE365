import 'package:meta/meta.dart';
import 'package:uuid/uuid.dart';

/// One key per user intent (layer 2 of "No double actions").
///
/// Create the key when the screen opens or the user starts the action, keep
/// it across retries of the SAME action, and send it as the
/// `Idempotency-Key` header. The server stores it in `core.idempotency_keys`
/// and returns the first result for a repeat.
@immutable
class IdempotencyKey {
  /// Creates a new time-ordered UUIDv7 key.
  IdempotencyKey.generate() : value = _uuid.v7();

  /// Wraps a key read back from storage. Throws if it is not a UUID.
  IdempotencyKey.parse(String raw) : value = raw.toLowerCase() {
    if (!Uuid.isValidUUID(fromString: value)) {
      throw FormatException('Not a UUID', raw);
    }
  }

  static const _uuid = Uuid();

  /// HTTP header name used by every write endpoint.
  static const header = 'Idempotency-Key';

  final String value;

  Map<String, String> toHeader() => {header: value};

  @override
  bool operator ==(Object other) =>
      other is IdempotencyKey && other.value == value;

  @override
  int get hashCode => value.hashCode;

  @override
  String toString() => value;
}
