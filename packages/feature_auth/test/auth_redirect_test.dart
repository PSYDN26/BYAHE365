import 'package:byahe_core/byahe_core.dart';
import 'package:feature_auth/feature_auth.dart';
import 'package:flutter_test/flutter_test.dart';

const _customerApp = AuthConfig(app: ByaheApp.customer, tagline: 't');

AuthSession _s(AppRole? role, [AccountStatus status = AccountStatus.active]) =>
    AuthSession(userId: 'u', role: role, status: status);

String? _go(String at, AuthSession? s, {bool ready = true}) => authRedirect(
  location: at,
  session: s,
  config: _customerApp,
  backendReady: ready,
);

void main() {
  test('offline preview guards nothing', () {
    expect(_go('/home', null, ready: false), isNull);
  });

  test('signed out: public pages stay, private pages go to sign-in', () {
    expect(_go('/', null), isNull);
    expect(_go('/otp?phone=1', null), isNull);
    expect(_go('/home', null), AuthPaths.signIn);
    expect(_go('/new-password', null), AuthPaths.signIn);
  });

  test('right role goes home from public pages', () {
    expect(_go('/sign-in', _s(AppRole.customer)), AuthPaths.home);
    expect(_go('/home', _s(AppRole.customer)), isNull);
    expect(_go('/new-password', _s(AppRole.customer)), isNull);
  });

  test('wrong role is sent to wrong-app page and kept there', () {
    expect(_go('/home', _s(AppRole.deliveryRider)), AuthPaths.wrongApp);
    expect(_go('/wrong-app', _s(AppRole.superAdmin)), isNull);
  });

  test('pending, suspended or no role go to pending page', () {
    expect(
      _go('/home', _s(AppRole.customer, AccountStatus.suspended)),
      AuthPaths.pending,
    );
    expect(_go('/home', _s(null)), AuthPaths.pending);
    expect(
      authRedirect(
        location: '/home',
        session: _s(AppRole.deliveryRider, AccountStatus.pendingReview),
        config: const AuthConfig(app: ByaheApp.partner, tagline: 't'),
        backendReady: true,
      ),
      AuthPaths.pending,
    );
  });

  test('pending partner may open the documents page only', () {
    String? go(String at) => authRedirect(
      location: at,
      session: _s(AppRole.deliveryRider, AccountStatus.pendingReview),
      config: const AuthConfig(app: ByaheApp.partner, tagline: 't'),
      backendReady: true,
    );
    expect(go(AuthPaths.documents), isNull);
    expect(go('/profile/addresses'), AuthPaths.pending);
  });
}
