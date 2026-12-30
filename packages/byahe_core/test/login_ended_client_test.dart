import 'package:byahe_core/byahe_core.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';

void main() {
  test('notices a replaced sign-in and keeps the answer readable', () async {
    var events = 0;
    final sub = LoginEndedClient.refused.listen((_) => events++);
    addTearDown(sub.cancel);
    Future<http.Response> ask(int status, String body) => LoginEndedClient(
      MockClient((_) async => http.Response(body, status)),
    ).get(Uri.parse('https://x.test'));

    expect((await ask(200, '"login_ended"')).body, '"login_ended"');
    expect((await ask(401, '{"message":"JWT expired"}')).statusCode, 401);
    await pumpEventQueue();
    expect(events, 0);
    final r = await ask(401, '{"code":"PT401","message":"login_ended"}');
    expect(r.body, contains('PT401'));
    await pumpEventQueue();
    expect(events, 1);
  });
}
