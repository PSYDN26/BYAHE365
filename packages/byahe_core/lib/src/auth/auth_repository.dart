import 'dart:async';
import 'dart:convert';

import 'package:byahe_core/src/auth/account_ban.dart';
import 'package:byahe_core/src/auth/account_closing.dart';
import 'package:byahe_core/src/auth/app_role.dart';
import 'package:byahe_core/src/auth/phone_number.dart';
import 'package:byahe_core/src/errors/app_failure.dart';
import 'package:flutter/foundation.dart' show kIsWeb, mapEquals;
import 'package:meta/meta.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';
import 'package:uuid/uuid.dart';

/// The signed-in account, read from the access token claims that
/// `core.custom_access_token_hook` adds.
@immutable
class AuthSession {
  const AuthSession({
    required this.userId,
    required this.role,
    required this.status,
    this.publicId,
    this.roles = const {},
    this.mustChangePassword = false,
    this.loginId,
  });

  final String userId;

  /// This sign-in (claim `session_id`): the same after a restart of the app,
  /// new after every sign-in. Null for tokens without it.
  final String? loginId;

  /// Null when the token has no role yet (hook not enabled or profile missing).
  final AppRole? role;
  final AccountStatus status;
  final String? publicId;

  /// Every role of the account with its own status (one number, several
  /// roles). Empty for tokens from before the `app_roles` claim.
  final Map<AppRole, AccountStatus> roles;

  /// Staff email account still on the first password given to it: the app
  /// sends it to the new-password page first. A nudge only, never used to
  /// allow anything (the claim comes from user metadata).
  final bool mustChangePassword;

  bool get isActive => status == AccountStatus.active;

  /// The same account seen from one app: [role] becomes the account's role
  /// for that app (staff first on web), or null when it has none there.
  /// Old tokens without [roles] are returned unchanged.
  AuthSession forApp(ByaheApp app) {
    if (roles.isEmpty) return this;
    AppRole? chosen;
    for (final r in app.roles) {
      final st = roles[r];
      if (st == null) continue;
      if (r.isStaff) {
        chosen = r;
        break;
      }
      if (chosen == null ||
          (st == AccountStatus.active &&
              roles[chosen] != AccountStatus.active)) {
        chosen = r;
      }
    }
    return AuthSession(
      userId: userId,
      role: chosen,
      status: chosen == null ? AccountStatus.active : roles[chosen]!,
      publicId: publicId,
      roles: roles,
      mustChangePassword: mustChangePassword,
      loginId: loginId,
    );
  }

  /// True when the account has roles, but none for [app].
  bool missingRoleFor(ByaheApp app) =>
      roles.isNotEmpty && !roles.keys.any(app.roles.contains);

  @override
  bool operator ==(Object other) =>
      other is AuthSession &&
      other.userId == userId &&
      other.role == role &&
      other.status == status &&
      other.publicId == publicId &&
      mapEquals(other.roles, roles) &&
      other.mustChangePassword == mustChangePassword &&
      other.loginId == loginId;

  @override
  int get hashCode => Object.hash(
    userId,
    role,
    status,
    publicId,
    mustChangePassword,
    loginId,
    Object.hashAllUnordered(roles.entries.map((e) => (e.key, e.value))),
  );
}

/// What kind of OTP the user is typing.
enum OtpPurpose { signUp, passwordReset }

/// Answer of [AuthRepository.claimLogin].
enum LoginClaim {
  /// This phone holds the app.
  kept,

  /// This phone holds the app now, and another one was logged out for it.
  moved,

  /// A newer sign-in on another phone holds the app.
  ended;

  static LoginClaim fromWire(String? w) => values.asNameMap()[w] ?? kept;
}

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
    String? captchaToken,
  });

  Future<void> verifyOtp({
    required PhoneNumber phone,
    required String code,
    required OtpPurpose purpose,
  });

  Future<void> resendOtp({
    required PhoneNumber phone,
    required OtpPurpose purpose,
    String? captchaToken,
  });

  Future<void> signIn({required PhoneNumber phone, required String password});

  /// Staff sign-in with email and password (web only). Staff accounts made
  /// in the Supabase dashboard have an email and no phone.
  Future<void> signInWithEmail({
    required String email,
    required String password,
  });

  /// First staff sign-in: email + one-time set-up code from a super admin;
  /// the person chooses [password]. Then signs in.
  Future<void> setUpStaff({
    required String email,
    required String code,
    required String password,
  });

  /// Sends a code; after [verifyOtp] the user is signed in and can call
  /// [setNewPassword].
  ///
  /// Every call that sends an SMS code first gets an OTP ticket from the
  /// server (IP and device limits; [captchaToken] is the Turnstile token on web).
  Future<void> requestPasswordReset(PhoneNumber phone, {String? captchaToken});

  Future<void> setNewPassword(String password);

  Future<void> signOut();

  /// Gets a new access token so role and status claims are current
  /// (after sign-up, or after an admin approves the account).
  Future<void> refreshSession();

  /// Locks the account, or only one partner role, after a password check.
  /// It is erased after 30 days (the answer has the date). Deleting the
  /// whole account also signs out.
  Future<AccountClosing> deleteAccount({
    required ClosingScope scope,
    required String password,
  });

  /// Open deletions of the signed-in account.
  Future<List<AccountClosing>> closings();

  /// Undoes a deletion before its erase date.
  Future<void> keepAccount(ClosingScope scope);

  /// Running bans of the signed-in account.
  Future<List<AccountBan>> bans();

  /// Asks staff to look at a ban again. Once per ban.
  Future<void> appealBan(int banId, String text);

  /// Adds a role to the signed-in account (no SMS code: the user signed in
  /// with their password). Customer is active at once; rider and merchant
  /// wait for review. Refreshes the token so the new role shows.
  Future<AccountStatus> addRole(AppRole role);

  /// Makes this sign-in the only one of the account in [app] (B365-095).
  /// The newest sign-in wins; the older phone is logged out.
  Future<LoginClaim> claimLogin(ByaheApp app);

  /// When another phone replaced the sign-in [loginId]; null when it ended in
  /// another way (Log out, a ban, an old session).
  Future<DateTime?> loginReplacedAt(String loginId);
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
    String? captchaToken,
  }) => _guard(() async {
    await _otpTicket(phone, captchaToken);
    final res = await _auth.signUp(
      phone: phone.e164,
      password: password,
      data: {
        'display_name': displayName.trim(),
        if (signUpAs == AppRole.deliveryRider || signUpAs == AppRole.merchant)
          'signup_as': signUpAs!.wire,
      },
    );
    // A number that is already registered and confirmed gets NO SMS: Supabase
    // answers with a placeholder user that has no identities. Say so plainly
    // (Sherwin, 2026-12-22) instead of opening an empty code screen.
    if (signUpHitExistingAccount(res.user)) throw numberInUse;
    return res;
  });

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
    String? captchaToken,
  }) => _guard(() async {
    await _otpTicket(phone, captchaToken);
    return switch (purpose) {
      OtpPurpose.signUp => _auth.resend(type: OtpType.sms, phone: phone.e164),
      OtpPurpose.passwordReset => _auth.signInWithOtp(
        phone: phone.e164,
        shouldCreateUser: false,
      ),
    };
  });

  @override
  Future<void> signIn({
    required PhoneNumber phone,
    required String password,
  }) => _guard(
    () => _auth.signInWithPassword(phone: phone.e164, password: password),
  );

  @override
  Future<void> requestPasswordReset(
    PhoneNumber phone, {
    String? captchaToken,
  }) => _guard(() async {
    await _otpTicket(phone, captchaToken);
    return _auth.signInWithOtp(phone: phone.e164, shouldCreateUser: false);
  });

  /// Asks the server for an OTP ticket (see otp-ticket Edge Function).
  Future<void> _otpTicket(PhoneNumber phone, String? captchaToken) async {
    try {
      await _client.functions.invoke(
        'otp-ticket',
        body: {
          'phone': phone.e164,
          'device': await deviceId(),
          'channel': kIsWeb ? 'web' : 'app',
          'turnstile_token': ?captchaToken,
        },
      );
    } on FunctionException catch (e) {
      throw ticketFailure(e.status, e.details);
    }
  }

  @override
  Future<void> setNewPassword(String password) => _guard(() async {
    await _auth.updateUser(
      UserAttributes(password: password, data: {'pw_changed': true}),
    );
    // New token so the first-password nudge goes away.
    await _auth.refreshSession();
    return null;
  });

  @override
  Future<void> setUpStaff({
    required String email,
    required String code,
    required String password,
  }) async {
    try {
      await _client.functions.invoke(
        'staff-setup',
        body: {
          'email': email.trim(),
          'code': code.trim(),
          'password': password,
        },
      );
    } on FunctionException catch (e) {
      throw staffSetupFailure(e.details);
    } on Exception catch (e) {
      if (e.toString().contains('SocketException') ||
          e.toString().contains('ClientException')) {
        throw const NetworkFailure();
      }
      rethrow;
    }
    await signInWithEmail(email: email, password: password);
  }

  @override
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) => _guard(
    () => _auth.signInWithPassword(email: email.trim(), password: password),
  );

  @override
  Future<void> signOut() => _guard(() => _auth.signOut());

  @override
  Future<void> refreshSession() => _guard(() async {
    if (_auth.currentSession == null) return null;
    return _auth.refreshSession();
  });

  @override
  Future<AccountClosing> deleteAccount({
    required ClosingScope scope,
    required String password,
  }) async {
    late AccountClosing closing;
    await _guard(() async {
      try {
        final res = await _client.functions.invoke(
          'account-delete',
          body: {'scope': scope.wire, 'password': password},
        );
        closing = AccountClosing.fromJson(res.data as Map<String, dynamic>);
      } on FunctionException catch (e) {
        // e.g. 409 open_orders: "Finish or cancel your open orders first…"
        throw deleteAccountFailure(e.details);
      }
      if (scope == ClosingScope.account) {
        await _auth.signOut();
      } else {
        await _auth.refreshSession();
      }
      return null;
    });
    return closing;
  }

  @override
  Future<List<AccountClosing>> closings() async {
    var list = <AccountClosing>[];
    await _guard(() async {
      final rows = await _client
          .schema('core')
          .rpc<List<dynamic>>('my_closings');
      list = [
        for (final r in rows)
          AccountClosing.fromJson(r as Map<String, dynamic>),
      ];
      return null;
    });
    return list;
  }

  @override
  Future<void> keepAccount(ClosingScope scope) => _guard(() async {
    try {
      await _client
          .schema('core')
          .rpc<void>('keep_account', params: {'p_scope': scope.wire});
    } on PostgrestException catch (e) {
      if (!e.message.contains('nothing_to_keep')) rethrow;
      throw const RejectedFailure(
        'This was already erased or kept. Please log in again.',
        code: 'nothing_to_keep',
      );
    }
    await _auth.refreshSession();
    return null;
  });

  @override
  Future<List<AccountBan>> bans() async {
    var list = <AccountBan>[];
    await _guard(() async {
      final rows = await _client.schema('core').rpc<List<dynamic>>('my_bans');
      list = [
        for (final r in rows) AccountBan.fromJson(r as Map<String, dynamic>),
      ];
      return null;
    });
    return list;
  }

  @override
  Future<void> appealBan(int banId, String text) => _guard(() async {
    try {
      await _client
          .schema('core')
          .rpc<void>(
            'appeal_ban',
            params: {'p_id': banId, 'p_text': text.trim()},
          );
    } on PostgrestException catch (e) {
      if (!e.message.contains('cannot_appeal')) rethrow;
      throw const RejectedFailure(
        'You already asked, or the ban has ended.',
        code: 'cannot_appeal',
      );
    }
    return null;
  });

  @override
  Future<AccountStatus> addRole(AppRole role) async {
    late AccountStatus status;
    await _guard(() async {
      try {
        final r = await _client
            .schema('core')
            .rpc<String>('add_my_role', params: {'p_role': role.wire});
        status = AccountStatus.fromWire(r);
      } on PostgrestException catch (e) {
        throw addRoleFailure(e.message);
      }
      await _auth.refreshSession();
      return null;
    });
    return status;
  }

  @override
  Future<LoginClaim> claimLogin(ByaheApp app) async {
    var claim = LoginClaim.kept;
    await _guard(() async {
      claim = LoginClaim.fromWire(
        await _client
            .schema('core')
            .rpc<String>('claim_app_login', params: {'p_app': app.name}),
      );
      return null;
    });
    return claim;
  }

  @override
  Future<DateTime?> loginReplacedAt(String loginId) async {
    DateTime? at;
    await _guard(() async {
      final r = await _client
          .schema('core')
          .rpc<String?>('login_ended_at', params: {'p_login': loginId});
      at = r == null ? null : DateTime.parse(r);
      return null;
    });
    return at;
  }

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

/// Sign-up with a number that already has a confirmed account.
const numberInUse = RejectedFailure(
  'This number already has a Byahe365 account. Sign in with your password '
  'to use it here (one number works for customer, rider and merchant). '
  'Forgot it? Use "Forgot password".',
  code: 'number_in_use',
);

/// True when Supabase answered a sign-up for an existing, confirmed number
/// (no SMS is sent then).
@visibleForTesting
bool signUpHitExistingAccount(User? user) =>
    user != null && (user.identities?.isEmpty ?? false);

/// Maps an otp-ticket refusal to a user-safe message.
@visibleForTesting
AppFailure ticketFailure(int status, Object? details) {
  final error = details is Map ? details['error'] : null;
  final code = error is Map ? error['code'] as String? : null;
  final message = error is Map ? error['message'] as String? : null;
  if (status == 429 || status == 403 || status == 400) {
    return RejectedFailure(
      message ?? 'Please wait a minute before trying again.',
      code: code ?? 'rate_limited',
    );
  }
  return const UnexpectedFailure(
    'We could not send the SMS. Please try again.',
  );
}

const _deviceKey = 'byahe_device_id';

/// A random id for this install (not a hardware id). Used only for the
/// per-device SMS code limit. Falls back to a fresh id if storage fails.
Future<String> deviceId() async {
  try {
    final prefs = await SharedPreferences.getInstance();
    final saved = prefs.getString(_deviceKey);
    if (saved != null) return saved;
    final id = const Uuid().v4();
    await prefs.setString(_deviceKey, id);
    return id;
  } on Object {
    return const Uuid().v4();
  }
}

/// Maps Supabase Auth errors to short, user-safe messages.
@visibleForTesting
AppFailure mapAuthError(String? status, String? code, String message) {
  // Older Auth answers carry no error_code, only this text.
  final kind =
      code ??
      (message.contains('Invalid login credentials')
          ? 'invalid_credentials'
          : null);
  switch (kind) {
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

/// The server's message for a refused account deletion.
AppFailure deleteAccountFailure(Object? details) {
  final error = details is Map ? details['error'] : null;
  if (error is Map && error['message'] is String) {
    return RejectedFailure(
      error['message'] as String,
      code: error['code'] as String?,
    );
  }
  return const UnexpectedFailure(
    'We could not delete the account. Please try again.',
  );
}

/// The server's message for a refused staff set-up.
AppFailure staffSetupFailure(Object? details) {
  if (details is Map) {
    final error = details['error'];
    if (error is Map && error['message'] is String) {
      return RejectedFailure(
        error['message'] as String,
        code: error['code'] as String?,
      );
    }
  }
  return const UnexpectedFailure(
    'We could not finish the set-up. Please try again.',
  );
}

/// Clear message for a refused [AuthRepository.addRole].
AppFailure addRoleFailure(String message) {
  if (message.contains('staff_account')) {
    return const RejectedFailure(
      'Staff numbers cannot be used for customer, rider or merchant '
      'accounts. Please use another number.',
      code: 'staff_account',
    );
  }
  if (message.contains('account_inactive')) {
    return const RejectedFailure(
      'This account is banned. Log in again to see why.',
      code: 'account_inactive',
    );
  }
  return const UnexpectedFailure('We could not add that. Please try again.');
}

/// Email-only account (no phone) that never changed its first password.
bool _firstStaffPassword(Map<String, dynamic> payload) {
  final email = payload['email'];
  final phone = payload['phone'];
  final meta = payload['user_metadata'];
  final changed = meta is Map && meta['pw_changed'] == true;
  return email is String &&
      email.isNotEmpty &&
      (phone is! String || phone.isEmpty) &&
      !changed;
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
    final loginId = payload['session_id'];
    final rawRoles = payload['app_roles'];
    final roles = <AppRole, AccountStatus>{
      if (rawRoles is Map)
        for (final e in rawRoles.entries)
          ?AppRole.fromWire(e.key): AccountStatus.fromWire(e.value),
    };
    return AuthSession(
      userId: userId,
      role: AppRole.fromWire(payload['app_role']),
      status: AccountStatus.fromWire(payload['app_status'] ?? 'active'),
      publicId: publicId is String ? publicId : null,
      roles: roles,
      mustChangePassword: _firstStaffPassword(payload),
      loginId: loginId is String ? loginId : null,
    );
  } on FormatException {
    return null;
  }
}
