import 'dart:async';
import 'dart:convert';

import 'package:byahe_core/src/auth/app_role.dart';
import 'package:byahe_core/src/auth/phone_number.dart';
import 'package:byahe_core/src/errors/app_failure.dart';
import 'package:meta/meta.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The signed-in account, read from the access token claims that
/// `core.custom_access_token_hook` adds.
@immutable
class AuthSession {
  const AuthSession({
    required this.userId,
    required this.role,
    required this.status,
    this.publicId,
  });

  final String userId;

  /// Null when the token has no role yet (hook not enabled or profile missing).
  final AppRole? role;
  final AccountStatus status;
  final String? publicId;

  bool get isActive => status == AccountStatus.active;

  @override
  bool operator ==(Object other) =>
      other is AuthSession &&
      other.userId == userId &&
      other.role == role &&
      other.status == status &&
      other.publicId == publicId;

  @override
  int get hashCode => Object.hash(userId, role, status, publicId);
}

/// What kind of OTP the user is typing.
enum OtpPurpose { signUp, passwordReset }

/// Account actions. Screens call this through controllers, never Supabase.
abstract interface class AuthRepository {
  /// Current session, then every change.
  Stream<AuthSession?> sessions();

  AuthSession? get current;

  /// Creates the account and sends an SMS code. [signUpAs] is only
  /// `delivery_rider` or `merchant` (pending review), or null for customers.
  Future<void> signUp({
    required PhoneNumber phone,
    required String password,
    required String displayName,
    AppRole? signUpAs,
  });

  Future<void> verifyOtp({
    required PhoneNumber phone,
    required String code,
    required OtpPurpose purpose,
  });

  Future<void> resendOtp({
    required PhoneNumber phone,
    required OtpPurpose purpose,
  });

  Future<void> signIn({required PhoneNumber phone, required String password});

  /// Sends a code; after [verifyOtp] the user is signed in and can call
  /// [setNewPassword].
  Future<void> requestPasswordReset(PhoneNumber phone);

  Future<void> setNewPassword(String password);

  Future<void> signOut();

  /// Gets a new access token so role and status claims are current
  /// (after sign-up, or after an admin approves the account).
  Future<void> refreshSession();

  /// Deletes the account on the server, then signs out.
  Future<void> deleteAccount();
}

/// Password rule shown on sign-up: 8+ characters with a letter and a number.
String? validatePassword(String value) {
  if (value.length < 8) return 'Use at least 8 characters.';
  if (!RegExp('[A-Za-z]').hasMatch(value) || !RegExp(r'\d').hasMatch(value)) {
    return 'Use letters and numbers.';
  }
  return null;
}

/// Supabase Auth implementation (phone + password, SMS via Semaphore hook).
class SupabaseAuthRepository implements AuthRepository {
  SupabaseAuthRepository(this._client);

  final SupabaseClient _client;

  GoTrueClient get _auth => _client.auth;

  @override
  AuthSession? get current => sessionFromJwt(_auth.currentSession?.accessToken);

  @override
  Stream<AuthSession?> sessions() async* {
    yield current;
    yield* _auth.onAuthStateChange
        .map((s) => sessionFromJwt(s.session?.accessToken))
        .distinct();
  }

  @override
  Future<void> signUp({
    required PhoneNumber phone,
    required String password,
    required String displayName,
    AppRole? signUpAs,
  }) => _guard(
    () => _auth.signUp(
      phone: phone.e164,
      password: password,
      data: {
        'display_name': displayName.trim(),
        if (signUpAs == AppRole.deliveryRider || signUpAs == AppRole.merchant)
          'signup_as': signUpAs!.wire,
      },
    ),
  );

  @override
  Future<void> verifyOtp({
    required PhoneNumber phone,
    required String code,
    required OtpPurpose purpose,
  }) => _guard(() async {
    await _auth.verifyOTP(phone: phone.e164, token: code, type: OtpType.sms);
    // The profile row is made when the user is created. If the first token
    // came without our claims, get one more token right away.
    if (current?.role == null) await _auth.refreshSession();
    return null;
  });

  @override
  Future<void> resendOtp({
    required PhoneNumber phone,
    required OtpPurpose purpose,
  }) => _guard(
    () => switch (purpose) {
      OtpPurpose.signUp => _auth.resend(type: OtpType.sms, phone: phone.e164),
      OtpPurpose.passwordReset => _auth.signInWithOtp(
        phone: phone.e164,
        shouldCreateUser: false,
      ),
    },
  );

  @override
  Future<void> signIn({
    required PhoneNumber phone,
    required String password,
  }) => _guard(
    () => _auth.signInWithPassword(phone: phone.e164, password: password),
  );

  @override
  Future<void> requestPasswordReset(PhoneNumber phone) => _guard(
    () => _auth.signInWithOtp(phone: phone.e164, shouldCreateUser: false),
  );

  @override
  Future<void> setNewPassword(String password) =>
      _guard(() => _auth.updateUser(UserAttributes(password: password)));

  @override
  Future<void> signOut() => _guard(() => _auth.signOut());

  @override
  Future<void> refreshSession() => _guard(() async {
    if (_auth.currentSession == null) return null;
    return _auth.refreshSession();
  });

  @override
  Future<void> deleteAccount() => _guard(() async {
    await _client.functions.invoke('account-delete');
    await _auth.signOut();
    return null;
  });

  Future<void> _guard(Future<Object?> Function() action) async {
    try {
      await action();
    } on AuthException catch (e) {
      throw mapAuthError(e.statusCode, e.code, e.message);
    } on FunctionException catch (e) {
      throw e.status == 401
          ? const AuthFailure()
          : const UnexpectedFailure(
              'We could not finish that. Please try again.',
            );
    } on TimeoutException {
      throw const NetworkFailure();
    } on Exception catch (e) {
      if (e.toString().contains('SocketException') ||
          e.toString().contains('ClientException')) {
        throw const NetworkFailure();
      }
      rethrow;
    }
  }
}

/// Maps Supabase Auth errors to short, user-safe messages.
@visibleForTesting
AppFailure mapAuthError(String? status, String? code, String message) {
  switch (code) {
    case 'invalid_credentials':
      return const RejectedFailure(
        'Wrong mobile number or password.',
        code: 'invalid_credentials',
      );
    case 'user_already_exists' || 'phone_exists':
      return const RejectedFailure(
        'This number already has an account. Please log in.',
        code: 'phone_exists',
      );
    case 'otp_expired':
      return const RejectedFailure(
        'The code is wrong or expired. Ask for a new code.',
        code: 'otp_expired',
      );
    case 'over_sms_send_rate_limit' || 'over_request_rate_limit':
      return const RejectedFailure(
        'Please wait a minute before trying again.',
        code: 'rate_limited',
      );
    case 'weak_password':
      return const RejectedFailure(
        'Choose a stronger password.',
        code: 'weak_password',
      );
    case 'phone_not_confirmed':
      return const RejectedFailure(
        'Please confirm your number with the SMS code first.',
        code: 'phone_not_confirmed',
      );
    case 'sms_send_failed':
      return const RejectedFailure(
        'We could not send the SMS. Check the number and try again.',
        code: 'sms_send_failed',
      );
  }
  if (status == '429') {
    return const RejectedFailure(
      'Please wait a minute before trying again.',
      code: 'rate_limited',
    );
  }
  return const UnexpectedFailure();
}

/// Reads our claims from a JWT without verifying it (the server verifies).
AuthSession? sessionFromJwt(String? jwt) {
  if (jwt == null) return null;
  final parts = jwt.split('.');
  if (parts.length != 3) return null;
  try {
    final payload = jsonDecode(
      utf8.decode(base64Url.decode(base64Url.normalize(parts[1]))),
    ) as Map<String, dynamic>;
    final userId = payload['sub'];
    if (userId is! String) return null;
    final publicId = payload['public_id'];
    return AuthSession(
      userId: userId,
      role: AppRole.fromWire(payload['app_role']),
      status: AccountStatus.fromWire(payload['app_status'] ?? 'active'),
      publicId: publicId is String ? publicId : null,
    );
  } on FormatException {
    return null;
  }
}
