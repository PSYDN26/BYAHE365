import 'dart:convert';
import 'dart:io';

import 'package:byahe_core/byahe_core.dart';
import 'package:feature_admin/feature_admin.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

/// The real repository against a local server that refuses with [reason]
/// (B365-057: refusals were shown as "No connection").
Future<AdminRepository> _refusing(String reason) async {
  final server = await HttpServer.bind(InternetAddress.loopbackIPv4, 0);
  server.listen((request) async {
    await request.drain<void>();
    request.response
      ..statusCode = 400
      ..headers.contentType = ContentType.json
      ..write(jsonEncode({'code': '22023', 'message': reason}));
    await request.response.close();
  });
  final client = SupabaseClient('http://127.0.0.1:${server.port}', 'test-key');
  addTearDown(() async {
    await client.dispose();
    await server.close(force: true);
  });
  return AdminRepository(client);
}

Matcher _rejected(String text) => throwsA(
  isA<RejectedFailure>().having((e) => e.message, 'message', contains(text)),
);

void main() {
  for (final (reason, text) in [
    ('own_order', 'cannot deliver their own order'),
    ('rider_busy', 'already has a job'),
    ('cannot_assign_now', 'before pick-up'),
    ('not_rider', 'not an approved rider'),
    ('reason_required', 'why you are changing the rider'),
  ]) {
    test('Assign rider refused with $reason says why', () async {
      final repo = await _refusing(reason);
      await expectLater(
        repo.assignRider('o1', 'r1', reason: 'No rider'),
        _rejected(text),
      );
    });
  }

  test('Rider cash refused with more_than_owed says why', () async {
    final repo = await _refusing('more_than_owed');
    await expectLater(
      repo.recordRemittance('r1', const Money(100)),
      _rejected('more than the rider owes'),
    );
  });
}
