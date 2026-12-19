/// Failures the UI knows how to show. Repositories map raw errors to these.
sealed class AppFailure implements Exception {
  const AppFailure(this.message);

  /// Short, plain message that is safe to show to the user.
  final String message;

  @override
  String toString() => 'AppFailure: $message';
}

/// No connection or a timeout. Safe to retry with the same idempotency key.
final class NetworkFailure extends AppFailure {
  const NetworkFailure([super.message = 'No connection. Please try again.']);
}

/// Signed out or session expired.
final class AuthFailure extends AppFailure {
  const AuthFailure([super.message = 'Please sign in again.']);
}

/// The server refused the action (rule, state or permission).
final class RejectedFailure extends AppFailure {
  const RejectedFailure(super.message, {this.code});

  /// Stable machine code from the server, for example `order_not_open`.
  final String? code;
}

/// Anything else. Logged to crash reports; user sees a general message.
final class UnexpectedFailure extends AppFailure {
  const UnexpectedFailure([super.message = 'Something went wrong.']);
}
