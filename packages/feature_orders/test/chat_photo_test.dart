import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:byahe_core/byahe_core.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Chat implements ChatRepository {
  int links = 0;
  bool fail = false;
  final messages = StreamController<List<ChatMessage>>();

  void push() => messages.add([
    ChatMessage(
      id: 1,
      sender: ChatSender.customer,
      senderId: 'c1',
      kind: ChatKind.depositProof,
      body: 'Proof of deposit',
      photoPath: 'o1/p.webp',
      at: DateTime.utc(2026, 12, 29),
    ),
  ]);

  @override
  Stream<List<ChatMessage>> watch(String orderId) => messages.stream;

  @override
  Future<String> photoUrl(String path) async {
    links++;
    if (fail) throw const NetworkFailure();
    return 'https://test.local/$path?token=$links';
  }

  @override
  Future<Set<String>> blocked() async => const {};

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

final Uint8List _png = base64Decode(
  'iVBORw0KGgoAAAANSUhEUgAAAAEAAAABCAYAAAAfFcSJAAAADUlEQVR42mNkYPhfDwAChwGA60e6kgAAAABJRU5ErkJggg==',
);

class _Http extends HttpOverrides {
  @override
  HttpClient createHttpClient(SecurityContext? context) => _Client();
}

class _Client implements HttpClient {
  @override
  Future<HttpClientRequest> getUrl(Uri url) async => _Request();
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _Request implements HttpClientRequest {
  @override
  Future<HttpClientResponse> close() async => _Response();
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

class _Response implements HttpClientResponse {
  @override
  int get statusCode => 200;
  @override
  int get contentLength => _png.length;
  @override
  HttpClientResponseCompressionState get compressionState =>
      HttpClientResponseCompressionState.notCompressed;
  @override
  StreamSubscription<List<int>> listen(
    void Function(List<int>)? onData, {
    Function? onError,
    void Function()? onDone,
    bool? cancelOnError,
  }) => Stream<List<int>>.value(Uint8List.fromList(_png)).listen(
    onData,
    onError: onError,
    onDone: onDone,
    cancelOnError: cancelOnError,
  );
  @override
  dynamic noSuchMethod(Invocation invocation) => null;
}

Future<void> _open(WidgetTester tester, _Chat chat, AppRole role) async {
  // Not awaited: a paused stream never finishes closing.
  addTearDown(() => unawaited(chat.messages.close()));
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        chatRepositoryProvider.overrideWithValue(chat),
        orderProvider('o1').overrideWith((ref) => const Stream.empty()),
        authSessionProvider.overrideWithValue(
          AsyncData(
            AuthSession(
              userId: 'u1',
              role: role,
              status: AccountStatus.active,
            ),
          ),
        ),
      ],
      child: const MaterialApp(home: ChatScreen(orderId: 'o1')),
    ),
  );
  chat.push();
  await _settle(tester);
}

/// Pictures decode outside the fake clock, so give them real time.
Future<void> _settle(WidgetTester tester) async {
  for (var i = 0; i < 5; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 20)),
    );
    await tester.pump(const Duration(milliseconds: 100));
  }
  await tester.pumpAndSettle();
}

double _zoom(WidgetTester tester) => tester
    .widget<InteractiveViewer>(find.byKey(const Key('photo-zoom')))
    .transformationController!
    .value
    .getMaxScaleOnAxis();

void main() {
  setUp(() => HttpOverrides.global = _Http());
  tearDown(() => HttpOverrides.global = null);

  for (final role in [
    AppRole.customer,
    AppRole.deliveryRider,
    AppRole.merchant,
    AppRole.csr,
  ]) {
    testWidgets('$role: tap opens the photo, then zoom and close', (
      tester,
    ) async {
      await _open(tester, _Chat(), role);
      await tester.tap(find.byKey(const Key('chat-photo')));
      await _settle(tester);
      expect(_zoom(tester), 1);

      final photo = find.byKey(const Key('photo-zoom'));
      await tester.tap(photo);
      await tester.pump(const Duration(milliseconds: 60));
      await tester.tap(photo);
      await _settle(tester);
      expect(_zoom(tester), closeTo(3, .01));

      await tester.tap(find.byKey(const Key('photo-zoom-in')));
      await _settle(tester);
      expect(_zoom(tester), closeTo(4.8, .01));
      for (var i = 0; i < 5; i++) {
        await tester.tap(find.byKey(const Key('photo-zoom-out')));
        await _settle(tester);
      }
      expect(_zoom(tester), closeTo(1, .01));

      await tester.tap(find.byKey(const Key('photo-close')));
      await _settle(tester);
      expect(photo, findsNothing);
      expect(find.byKey(const Key('chat-photo')), findsOneWidget);
    });
  }

  testWidgets('pinch zooms and Esc closes', (tester) async {
    await _open(tester, _Chat(), AppRole.customer);
    await tester.tap(find.byKey(const Key('chat-photo')));
    await _settle(tester);
    final c = tester.getCenter(find.byKey(const Key('photo-zoom')));
    final a = await tester.startGesture(c - const Offset(40, 0));
    final b = await tester.startGesture(c + const Offset(40, 0), pointer: 9);
    await a.moveBy(const Offset(-80, 0));
    await b.moveBy(const Offset(80, 0));
    await tester.pump();
    await a.up();
    await b.up();
    await _settle(tester);
    expect(_zoom(tester), greaterThan(1.2));
    await tester.sendKeyEvent(LogicalKeyboardKey.escape);
    await _settle(tester);
    expect(find.byKey(const Key('photo-zoom')), findsNothing);
  });

  testWidgets('long-press on the photo still opens the report menu', (
    tester,
  ) async {
    await _open(tester, _Chat(), AppRole.customer);
    await tester.longPress(find.byKey(const Key('chat-photo')));
    await _settle(tester);
    expect(find.text('Report this message'), findsOneWidget);
    expect(find.byKey(const Key('photo-zoom')), findsNothing);
  });

  testWidgets('a chat refresh keeps the photo; a failed photo can be retried', (
    tester,
  ) async {
    final chat = _Chat()..fail = true;
    await _open(tester, chat, AppRole.customer);
    expect(find.byKey(const Key('chat-photo-retry')), findsOneWidget);
    chat.fail = false;
    await tester.tap(find.byKey(const Key('chat-photo-retry')));
    await _settle(tester);
    expect(find.byKey(const Key('chat-photo')), findsOneWidget);
    expect(chat.links, 2);
    chat.push();
    await _settle(tester);
    expect(chat.links, 2);
  });
}
