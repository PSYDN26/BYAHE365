import 'dart:async';
import 'dart:convert';

import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

/// The HTTP client of the backend. The server refuses every request of a
/// sign-in that another phone replaced (B365-095, `core.check_login`); this
/// notices the refusal, whichever screen sent the request.
class LoginEndedClient extends http.BaseClient {
  LoginEndedClient([http.Client? inner]) : _inner = inner ?? http.Client();

  final http.Client _inner;

  static final _refused = StreamController<void>.broadcast();

  /// One event per refused request.
  static Stream<void> get refused => _refused.stream;

  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) async {
    final r = await _inner.send(request);
    if (r.statusCode != 401) return r;
    final body = await r.stream.toBytes();
    if (utf8.decode(body, allowMalformed: true).contains('"login_ended"')) {
      _refused.add(null);
    }
    return http.StreamedResponse(
      Stream.value(body),
      r.statusCode,
      contentLength: body.length,
      request: r.request,
      headers: r.headers,
      isRedirect: r.isRedirect,
      persistentConnection: r.persistentConnection,
      reasonPhrase: r.reasonPhrase,
    );
  }

  @override
  void close() => _inner.close();
}

/// Requests refused because another phone replaced this sign-in.
final loginRefusedProvider = Provider<Stream<void>>(
  (ref) => LoginEndedClient.refused,
);
