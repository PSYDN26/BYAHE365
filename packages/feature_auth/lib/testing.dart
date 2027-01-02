/// Test helpers. Import only from tests.
library;

import 'dart:async';

import 'package:byahe_core/byahe_core.dart';

/// In-memory [AuthRepository] for widget tests and offline demos.
class FakeAuthRepository implements AuthRepository {
  FakeAuthRepository({
    AuthSession? initial,
    this.roleOnSignIn = AppRole.customer,
  }) : _current = initial;

  final AppRole roleOnSignIn;
  final _changes = StreamController<AuthSession?>.broadcast();
  AuthSession? _current;
  final List<String> calls = [];

  /// Set to make the next call fail with this failure.
  AppFailure? failNext;

  void emit(AuthSession? session) {
    _current = session;
    _changes.add(session);
  }

  Future<void> _step(String name, [void Function()? after]) async {
    calls.add(name);
    final f = failNext;
    if (f != null) {
      failNext = null;
      throw f;
    }
    after?.call();
  }

  AuthSession _session(AppRole role) => AuthSession(
    userId: 'user-1',
    role: role,
    status: AccountStatus.active,
    publicId: 'BYAHE-TEST23',
  );

  @override
  AuthSession? get current => _current;

  @override
  Stream<AuthSession?> sessions() async* {
    yield _current;
    yield* _changes.stream;
  }

  @override
  Future<void> signUp({
    required PhoneNumber phone,
    required String password,
    required String displayName,
    AppRole? signUpAs,
    String? captchaToken,
  }) => _step('signUp:${phone.e164}:${signUpAs?.wire ?? 'customer'}');

  @override
  Future<void> verifyOtp({
    required PhoneNumber phone,
    required String code,
    required OtpPurpose purpose,
  }) => _step('verifyOtp:$code', () => emit(_session(roleOnSignIn)));

  @override
  Future<void> resendOtp({
    required PhoneNumber phone,
    required OtpPurpose purpose,
    String? captchaToken,
  }) => _step('resendOtp');

  @override
  Future<void> signIn({required PhoneNumber phone, required String password}) =>
      _step('signIn:${phone.e164}', () => emit(_session(roleOnSignIn)));

  @override
  Future<void> signInWithEmail({
    required String email,
    required String password,
  }) => _step('signInWithEmail:$email', () => emit(_session(roleOnSignIn)));

  @override
  Future<void> setUpStaff({
    required String email,
    required String code,
    required String password,
  }) => _step('setUpStaff:$email:$code', () => emit(_session(roleOnSignIn)));

  @override
  Future<void> requestPasswordReset(
    PhoneNumber phone, {
    String? captchaToken,
  }) => _step('requestPasswordReset');

  @override
  Future<void> setNewPassword(String password) => _step('setNewPassword');

  @override
  Future<void> signOut() => _step('signOut', () => emit(null));

  @override
  Future<void> refreshSession() => _step('refreshSession', () {
    final next = nextRefresh;
    if (next != null) {
      nextRefresh = null;
      emit(next);
    }
  });

  /// The session the next [refreshSession] brings (e.g. just approved).
  AuthSession? nextRefresh;

  /// Open deletions that [closings] answers with.
  List<AccountClosing> open = [];

  @override
  Future<AccountClosing> deleteAccount({
    required ClosingScope scope,
    required String password,
  }) async {
    final closing = AccountClosing(
      scope: scope,
      eraseOn: DateTime.utc(2027, 1, 28),
    );
    await _step('deleteAccount:${scope.wire}:$password', () {
      open = [...open, closing];
      if (scope == ClosingScope.account) emit(null);
    });
    return closing;
  }

  @override
  Future<List<AccountClosing>> closings() async => open;

  @override
  Future<void> keepAccount(ClosingScope scope) =>
      _step('keepAccount:${scope.wire}', () {
        open = [...open.where((c) => c.scope != scope)];
        final next = nextRefresh;
        if (next != null) {
          nextRefresh = null;
          emit(next);
        }
      });

  /// Running bans that [bans] answers with.
  List<AccountBan> banned = [];

  @override
  Future<List<AccountBan>> bans() async => banned;

  @override
  Future<void> appealBan(int banId, String text) =>
      _step('appealBan:$banId:$text', () {
        banned = [
          for (final b in banned)
            if (b.id != banId)
              b
            else
              AccountBan(
                id: b.id,
                scope: b.scope,
                reason: b.reason,
                endsAt: b.endsAt,
                appealed: true,
                cashOwedCentavos: b.cashOwedCentavos,
              ),
        ];
      });

  @override
  Future<AccountStatus> addRole(AppRole role) async {
    final status = role == AppRole.customer
        ? AccountStatus.active
        : AccountStatus.pendingReview;
    await _step('addRole:${role.wire}', () {
      final now = _current;
      if (now == null) return;
      emit(
        AuthSession(
          userId: now.userId,
          role: now.role,
          status: now.status,
          publicId: now.publicId,
          roles: {...now.roles, role: status},
        ),
      );
    });
    return status;
  }

  /// Answer of the next [claimLogin].
  LoginClaim nextClaim = LoginClaim.kept;

  /// Sign-ins that another phone replaced.
  final Map<String, DateTime> replaced = {};

  @override
  Future<LoginClaim> claimLogin(ByaheApp app) async {
    await _step('claimLogin:${app.name}');
    return nextClaim;
  }

  @override
  Future<DateTime?> loginReplacedAt(String loginId) async => replaced[loginId];
}
