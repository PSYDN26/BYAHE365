import 'dart:async';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_notify/byahe_notify.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

Order _order(String status, {String? rider = 'r1', String? store = 's1'}) =>
    Order.fromRow({
      'id': 'o1',
      'code': 'BY-1',
      'service': 'food',
      'status': status,
      'customer_id': 'c1',
      'store_id': store,
      'rider_id': rider,
      'items_total_centavos': 20000,
      'delivery_fee_centavos': 4900,
      'rider_pay_centavos': 3920,
      'deposit_centavos': 0,
      'cash_due_centavos': 24900,
      'if_missing': 'remove',
      'pickup_text': 'A',
      'dropoff_text': 'B',
      'placed_at': DateTime.now().toUtc().toIso8601String(),
      'version': 1,
    });

Call _call(CallStatus s, {String caller = 'c1', String callee = 'r1'}) => Call(
  id: 'k1',
  orderId: 'o1',
  callerId: caller,
  calleeId: callee,
  status: s,
  createdAt: DateTime.now(),
);

class _Repo implements CallRepository {
  CallStatus status = CallStatus.ringing;
  final sent = <String>[];
  final inbox = <CallSignal>[];
  Call? ringing;
  AppFailure? startError;
  AppFailure? answerError;
  int ended = 0;
  bool relay = false;

  @override
  Future<void> answer(String callId) async {
    if (answerError case final e?) throw e;
    status = CallStatus.active;
  }

  @override
  Future<Call?> call(String callId) async => _call(status);

  @override
  Future<CallStatus> end(String callId) async {
    ended++;
    return status = CallStatus.ended;
  }

  @override
  Future<CallIce> ice(String callId) async => (
    servers: const [
      {'urls': 'stun:stun.cloudflare.com:3478'},
    ],
    relay: relay,
  );

  @override
  Future<Call?> ringingFor(String userId) async => ringing;

  @override
  Future<void> signal(
    String callId,
    String kind,
    Map<String, dynamic> data,
  ) async => sent.add(kind);

  @override
  Future<List<CallSignal>> signals(String callId, {int afterId = 0}) async =>
      inbox.where((s) => s.id > afterId).toList();

  @override
  Future<String> start(String orderId, CallTarget to) async {
    if (startError case final e?) throw e;
    return 'k1';
  }
}

class _Alerts implements CallAlerts {
  final log = <String>[];
  final openedNow = StreamController<void>.broadcast();
  OpenedCall? answered;

  @override
  Stream<void> get opened => openedNow.stream;
  @override
  Future<OpenedCall?> takeOpened() async {
    final c = answered;
    answered = null;
    return c;
  }

  @override
  Future<void> configure({required String url, required String key}) async {}
  @override
  Future<void> startRing() async => log.add('ring');
  @override
  Future<void> stopRing() async => log.add('stop');
  @override
  Future<void> callDone() async => log.add('done');
  @override
  Future<List<CallBlock>> blocks() async => const [];
  @override
  Future<void> fix(CallBlock block) async {}
  @override
  void dispose() {}
}

class _Media implements CallMedia {
  void Function(MediaState)? state;
  final log = <String>[];

  @override
  Future<void> open(
    List<Map<String, dynamic>> iceServers, {
    required void Function(Map<String, dynamic>) onIce,
    required void Function(MediaState) onState,
  }) async {
    state = onState;
    log.add('open');
  }

  @override
  Future<Map<String, dynamic>> offer() async => {'type': 'offer', 'sdp': 'x'};

  @override
  Future<Map<String, dynamic>> answer(Map<String, dynamic> offer) async {
    log.add('answer');
    return {'type': 'answer', 'sdp': 'y'};
  }

  @override
  Future<void> accept(Map<String, dynamic> answer) async => log.add('accept');

  @override
  Future<void> addIce(Map<String, dynamic> candidate) async => log.add('ice');

  @override
  Future<void> setMuted({required bool muted}) async => log.add('mute $muted');

  @override
  Future<void> setSpeaker({required bool on}) async => log.add('speaker $on');

  @override
  Future<void> close() async => log.add('close');
}

CallSignal _sig(int id, String kind, {String from = 'c1'}) =>
    CallSignal.fromRow({
      'id': id,
      'from_id': from,
      'kind': kind,
      'payload': {'x': id},
    });

void main() {
  group('callTargetsFor', () {
    test('customer can call the rider and the store before pickup', () {
      expect(callTargetsFor(_order('accepted'), AppRole.customer, 'c1'), [
        CallTarget.rider,
        CallTarget.store,
      ]);
    });

    test('nobody calls the store after pickup; no rider means no rider', () {
      expect(callTargetsFor(_order('picked_up'), AppRole.customer, 'c1'), [
        CallTarget.rider,
      ]);
      expect(
        callTargetsFor(_order('placed', rider: null), AppRole.customer, 'c1'),
        [CallTarget.store],
      );
    });

    test('only the assigned rider can call', () {
      expect(callTargetsFor(_order('accepted'), AppRole.deliveryRider, 'r1'), [
        CallTarget.customer,
        CallTarget.store,
      ]);
      expect(
        callTargetsFor(_order('accepted'), AppRole.deliveryRider, 'r2'),
        isEmpty,
      );
    });

    test('a store can call in every mode', () {
      final o = _order('accepted');
      expect(callTargetsFor(o, AppRole.merchant, 'm1'), [
        CallTarget.customer,
        CallTarget.rider,
      ]);
    });

    test('an owner who ordered from their own store does not call self', () {
      expect(
        callTargetsFor(
          _order('accepted'),
          AppRole.merchant,
          'c1',
        ),
        [CallTarget.rider],
      );
    });

    test('finished orders have no calls', () {
      expect(
        callTargetsFor(_order('delivered'), AppRole.customer, 'c1'),
        isEmpty,
      );
    });
  });

  group('CallSession', () {
    test('caller sends an offer, takes the answer, then ICE', () async {
      final repo = _Repo();
      final media = _Media();
      final s = CallSession(
        repo: repo,
        media: media,
        callId: 'k1',
        me: 'c1',
        incoming: false,
        poll: const Duration(milliseconds: 10),
      );
      await s.dial();
      expect(repo.sent, ['offer']);
      repo
        ..status = CallStatus.active
        ..inbox.addAll([
          _sig(1, 'ice', from: 'r1'),
          _sig(2, 'answer', from: 'r1'),
        ]);
      await Future<void>.delayed(const Duration(milliseconds: 60));
      // ICE that came before the answer waits, then is added.
      expect(media.log, containsAllInOrder(['open', 'accept', 'ice']));
      media.state!(MediaState.connected);
      expect(s.view.value.phase, CallPhase.connected);
      await s.hangUp();
      expect(s.view.value.phase, CallPhase.ended);
      expect(repo.ended, 1);
      expect(media.log.last, 'close');
      s.dispose();
    });

    test('callee answers the offer', () async {
      final repo = _Repo()..inbox.add(_sig(1, 'offer'));
      final media = _Media();
      final s = CallSession(
        repo: repo,
        media: media,
        callId: 'k1',
        me: 'r1',
        incoming: true,
        poll: const Duration(milliseconds: 10),
      );
      expect(s.view.value.phase, CallPhase.incoming);
      await s.pickUp();
      await Future<void>.delayed(const Duration(milliseconds: 40));
      expect(repo.sent, contains('answer'));
      expect(media.log, contains('answer'));
      s.dispose();
    });

    test('a missed call ends with "No answer"', () async {
      final repo = _Repo();
      final s = CallSession(
        repo: repo,
        media: _Media(),
        callId: 'k1',
        me: 'c1',
        incoming: false,
        poll: const Duration(milliseconds: 10),
      );
      await s.dial();
      repo.status = CallStatus.missed;
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(s.view.value.phase, CallPhase.ended);
      expect(s.view.value.message, 'No answer');
      s.dispose();
    });

    test('ringing stops when the caller hangs up', () async {
      final repo = _Repo();
      final s = CallSession(
        repo: repo,
        media: _Media(),
        callId: 'k1',
        me: 'r1',
        incoming: true,
        poll: const Duration(milliseconds: 10),
      );
      repo.status = CallStatus.missed;
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(s.view.value.message, 'Missed call');
      expect(repo.ended, 0);
      s.dispose();
    });

    test('answered on another device: that call is not ended', () async {
      final repo = _Repo()
        ..answerError = const RejectedFailure('This call is over.');
      final s = CallSession(
        repo: repo,
        media: _Media(),
        callId: 'k1',
        me: 'r1',
        incoming: true,
      );
      await s.pickUp();
      expect(s.view.value.phase, CallPhase.ended);
      expect(repo.ended, 0);
      s.dispose();
    });

    test('the caller stops after the ring time', () async {
      final repo = _Repo();
      final s = CallSession(
        repo: repo,
        media: _Media(),
        callId: 'k1',
        me: 'c1',
        incoming: false,
        ringFor: const Duration(milliseconds: 30),
      );
      await s.dial();
      await Future<void>.delayed(const Duration(milliseconds: 60));
      expect(s.view.value.message, 'No answer');
      expect(repo.ended, 1);
      s.dispose();
    });

    test('declining while ringing says so', () async {
      final repo = _Repo();
      final s = CallSession(
        repo: repo,
        media: _Media(),
        callId: 'k1',
        me: 'r1',
        incoming: true,
      );
      await s.hangUp();
      expect(s.view.value.message, 'Call declined');
      expect(repo.ended, 1);
      s.dispose();
    });
  });

  group('screens', () {
    Widget app(
      _Repo repo,
      _Media media,
      Widget home, {
      String me = 'c1',
      _Alerts? alerts,
    }) {
      final router = GoRouter(
        routes: [
          GoRoute(
            path: '/',
            builder: (_, _) => Scaffold(body: home),
          ),
          GoRoute(
            path: '/calls/:id',
            builder: (_, st) => CallScreen(
              callId: st.pathParameters['id']!,
              incoming: st.uri.queryParameters['in'] == '1',
              answer: st.uri.queryParameters['answer'] == '1',
            ),
          ),
        ],
      );
      return ProviderScope(
        overrides: [
          storeMessagesProvider.overrideWith(
            (_, _) => Stream.value(const <WaitingMessage>[]),
          ),
          blockedUsersProvider.overrideWith((_) async => <String>{}),
          appEnvProvider.overrideWithValue(AppEnv.fromDefines()),
          callAlertsProvider.overrideWithValue(alerts ?? _Alerts()),
          callRepositoryProvider.overrideWithValue(repo),
          callMediaFactoryProvider.overrideWithValue(() => media),
          authSessionProvider.overrideWithValue(
            AsyncData(
              AuthSession(
                userId: me,
                role: AppRole.customer,
                status: AccountStatus.active,
              ),
            ),
          ),
        ],
        child: MaterialApp.router(
          theme: buildByaheTheme(),
          routerConfig: router,
        ),
      );
    }

    testWidgets('Call rider opens the call screen, then mute and hang up', (
      tester,
    ) async {
      final repo = _Repo();
      final media = _Media();
      await tester.pumpWidget(
        app(
          repo,
          media,
          const CallButton(orderId: 'o1', to: CallTarget.rider),
        ),
      );
      await tester.tap(find.byKey(const Key('call-rider')));
      await tester.pumpAndSettle();
      expect(find.text('Calling…'), findsOneWidget);
      expect(find.text('Your number is not shown.'), findsOneWidget);
      await tester.tap(find.byKey(const Key('call-mute')));
      await tester.pump();
      expect(find.text('Unmute'), findsOneWidget);
      expect(media.log, contains('mute true'));
      await tester.tap(find.byKey(const Key('call-hangup')));
      await tester.pump();
      expect(find.text('Call ended'), findsOneWidget);
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('call-rider')), findsOneWidget);
    });

    testWidgets('over the POS a call is a small window', (tester) async {
      tester.view
        ..physicalSize = const Size(1280, 700)
        ..devicePixelRatio = 1;
      addTearDown(tester.view.reset);
      var taps = 0;
      await tester.pumpWidget(
        app(
          _Repo(),
          _Media(),
          StorePopupHost(
            storeId: 's1',
            child: Column(
              children: [
                const CallButton(orderId: 'o1', to: CallTarget.customer),
                TextButton(
                  onPressed: () => taps++,
                  child: const Text('Accept order'),
                ),
              ],
            ),
          ),
        ),
      );
      await tester.tap(find.byKey(const Key('call-customer')));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('call-popup')), findsOneWidget);
      expect(find.text('Calling…'), findsOneWidget);
      await tester.tap(find.text('Accept order'));
      expect(taps, 1);
      await tester.tap(find.byKey(const Key('call-hangup')));
      await tester.pump(const Duration(seconds: 3));
      await tester.pump();
      expect(find.byKey(const Key('call-popup')), findsNothing);
      expect(find.text('Accept order'), findsOneWidget);
    });

    testWidgets('a refused call shows the reason', (tester) async {
      final repo = _Repo()
        ..startError = const RejectedFailure(
          'The line is busy.',
          code: 'line_busy',
        );
      await tester.pumpWidget(
        app(
          repo,
          _Media(),
          const CallButton(orderId: 'o1', to: CallTarget.store),
        ),
      );
      await tester.tap(find.byKey(const Key('call-store')));
      await tester.pumpAndSettle();
      expect(find.text('The line is busy.'), findsOneWidget);
      expect(find.text('Calling…'), findsNothing);
    });

    testWidgets('incoming call rings and can be answered', (tester) async {
      final repo = _Repo()..ringing = _call(CallStatus.ringing);
      final media = _Media();
      final alerts = _Alerts();
      late GoRouter router;
      await tester.pumpWidget(
        app(
          repo,
          media,
          Builder(
            builder: (context) {
              router = GoRouter.of(context);
              return IncomingCallWatcher(
                every: const Duration(milliseconds: 100),
                onIncoming: (id, {required answer}) => unawaited(
                  router.push(
                    CallPaths.call(id, incoming: true, answer: answer),
                  ),
                ),
                child: const Text('home'),
              );
            },
          ),
          me: 'r1',
          alerts: alerts,
        ),
      );
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pumpAndSettle();
      expect(find.text('Incoming call about your order'), findsOneWidget);
      expect(alerts.log, ['ring']);
      await tester.tap(find.byKey(const Key('call-answer')));
      await tester.pump();
      expect(alerts.log, ['ring', 'stop']);
      expect(find.text('Connecting…'), findsOneWidget);
      expect(media.log, contains('open'));
      await tester.tap(find.byKey(const Key('call-hangup')));
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
    });

    testWidgets('Answer on the lock screen opens the call and picks up', (
      tester,
    ) async {
      final repo = _Repo();
      final media = _Media();
      final alerts = _Alerts()..answered = (callId: 'k1', answer: true);
      late GoRouter router;
      await tester.pumpWidget(
        app(
          repo,
          media,
          Builder(
            builder: (context) {
              router = GoRouter.of(context);
              return IncomingCallWatcher(
                onIncoming: (id, {required answer}) => unawaited(
                  router.push(
                    CallPaths.call(id, incoming: true, answer: answer),
                  ),
                ),
                child: const Text('home'),
              );
            },
          ),
          me: 'r1',
          alerts: alerts,
        ),
      );
      await tester.pump();
      await tester.pump(const Duration(milliseconds: 500));
      expect(repo.status, CallStatus.active);
      expect(media.log, contains('open'));
      expect(alerts.log, isNot(contains('ring')));
      await tester.tap(find.byKey(const Key('call-hangup')));
      await tester.pump(const Duration(seconds: 3));
      await tester.pumpAndSettle();
      expect(find.text('home'), findsOneWidget);
      expect(alerts.log, contains('done'));
    });
  });
}
