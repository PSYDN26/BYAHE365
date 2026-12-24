import 'dart:convert';

import 'package:byahe_core/byahe_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart' show User, UserIdentity;

String _jwt(Map<String, Object?> claims) {
  String part(Object o) =>
      base64Url.encode(utf8.encode(jsonEncode(o))).replaceAll('=', '');
  return '${part({'alg': 'HS256'})}.${part(claims)}.sig';
}

void main() {
  group('PhoneNumber', () {
    test('accepts PH mobile formats', () {
      for (final input in [
        '09171234567',
        '9171234567',
        '639171234567',
        '+63 917 123 4567',
      ]) {
        expect(
          PhoneNumber.tryParse(input)?.e164,
          '+639171234567',
          reason: input,
        );
      }
    });

    test('rejects other numbers', () {
      for (final input in ['', '0917123456', '08171234567', '+14155550123']) {
        expect(PhoneNumber.tryParse(input), isNull, reason: input);
      }
    });

    test('display format', () {
      expect(PhoneNumber.tryParse('09171234567')!.display, '0917 123 4567');
    });
  });

  group('sessionFromJwt', () {
    test('reads role, status and public id', () {
      final s = sessionFromJwt(
        _jwt({
          'sub': 'u1',
          'app_role': 'delivery_rider',
          'app_status': 'pending_review',
          'public_id': 'BYAHE-ABC234',
        }),
      )!;
      expect(s.role, AppRole.deliveryRider);
      expect(s.status, AccountStatus.pendingReview);
      expect(s.publicId, 'BYAHE-ABC234');
      expect(ByaheApp.forRole(s.role!), ByaheApp.partner);
    });

    test('missing role is null, junk token is null', () {
      expect(sessionFromJwt(_jwt({'sub': 'u1'}))!.role, isNull);
      expect(sessionFromJwt('nope'), isNull);
      expect(sessionFromJwt(null), isNull);
    });
  });

  group('one number, several roles', () {
    final s = sessionFromJwt(
      _jwt({
        'sub': 'u1',
        'app_role': 'customer',
        'app_status': 'active',
        'app_roles': {
          'customer': 'active',
          'merchant': 'pending_review',
          'unknown_role': 'active',
        },
      }),
    )!;

    test('reads every role with its status', () {
      expect(s.roles, {
        AppRole.customer: AccountStatus.active,
        AppRole.merchant: AccountStatus.pendingReview,
      });
    });

    test('the app decides the role', () {
      expect(s.forApp(ByaheApp.customer).role, AppRole.customer);
      final web = s.forApp(ByaheApp.web);
      expect(web.role, AppRole.merchant);
      expect(web.status, AccountStatus.pendingReview);
      final rider = s.forApp(ByaheApp.partner);
      expect(rider.role, isNull);
      expect(rider.missingRoleFor(ByaheApp.partner), isTrue);
      expect(s.missingRoleFor(ByaheApp.customer), isFalse);
    });

    test('old tokens without roles stay as they are', () {
      final old = sessionFromJwt(
        _jwt({'sub': 'u1', 'app_role': 'customer', 'app_status': 'active'}),
      )!;
      expect(old.roles, isEmpty);
      expect(old.forApp(ByaheApp.partner), old);
      expect(old.missingRoleFor(ByaheApp.partner), isFalse);
    });
  });

  test('email-only account on its first password is flagged', () {
    bool flag(Map<String, dynamic> extra) =>
        sessionFromJwt(_jwt({'sub': 'u1', ...extra}))!.mustChangePassword;
    expect(flag({'email': 'admin@x.test', 'phone': ''}), isTrue);
    expect(
      flag({
        'email': 'admin@x.test',
        'user_metadata': {'pw_changed': true},
      }),
      isFalse,
    );
    expect(flag({'email': 'a@x.test', 'phone': '639171234567'}), isFalse);
    expect(flag({'phone': '639171234567'}), isFalse);
  });

  test('staff_account refusal has a clear message', () {
    expect(addRoleFailure('staff_account').message, contains('Staff numbers'));
    expect(addRoleFailure('x'), isA<UnexpectedFailure>());
  });

  test('every role belongs to exactly one app', () {
    for (final role in AppRole.values) {
      expect(
        ByaheApp.values.where((a) => a.roles.contains(role)),
        hasLength(1),
        reason: role.name,
      );
    }
  });

  test('password rule', () {
    expect(validatePassword('short1'), isNotNull);
    expect(validatePassword('longenough'), isNotNull);
    expect(validatePassword('longenough1'), isNull);
  });

  test('auth errors map to safe messages', () {
    expect(
      (mapAuthError('400', 'invalid_credentials', 'x') as RejectedFailure).code,
      'invalid_credentials',
    );
    expect(mapAuthError('429', null, 'x'), isA<RejectedFailure>());
    expect(
      (mapAuthError(
        '400',
        null,
        'Invalid login credentials',
      ) as RejectedFailure).code,
      'invalid_credentials',
    );
    expect(
      mapAuthError('500', null, 'secret detail'),
      isA<UnexpectedFailure>(),
    );
  });

  test('sign-up with a used number is detected (no SMS is sent)', () {
    User user({required List<UserIdentity> identities}) => User(
      id: 'u1',
      appMetadata: const {},
      userMetadata: const {},
      aud: 'authenticated',
      createdAt: '2026-12-22T00:00:00Z',
      identities: identities,
    );
    expect(signUpHitExistingAccount(user(identities: const [])), isTrue);
    expect(
      signUpHitExistingAccount(
        user(
          identities: [
            const UserIdentity(
              id: 'i1',
              userId: 'u1',
              identityData: {},
              identityId: 'i1',
              provider: 'phone',
              createdAt: '2026-12-22T00:00:00Z',
              lastSignInAt: '2026-12-22T00:00:00Z',
            ),
          ],
        ),
      ),
      isFalse,
    );
    expect(signUpHitExistingAccount(null), isFalse);
    expect(numberInUse.code, 'number_in_use');
  });

  test('otp-ticket refusals show the server message', () {
    final f = ticketFailure(429, {
      'error': {
        'code': 'ip_limit',
        'message': 'Too many codes from this network.',
      },
    });
    expect(f, isA<RejectedFailure>());
    expect((f as RejectedFailure).code, 'ip_limit');
    expect(f.message, 'Too many codes from this network.');
    expect(ticketFailure(500, null), isA<UnexpectedFailure>());
  });
}
