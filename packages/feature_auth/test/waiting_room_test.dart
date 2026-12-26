import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_auth/feature_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeWaiting implements WaitingRepository {
  _FakeWaiting({this.failPromos = false});

  final bool failPromos;

  @override
  Future<Application> application(AppRole role) async => Application.fromJson({
    'role': role.wire,
    'status': 'pending_review',
    'required': const ['government_id', 'selfie', 'drivers_license'],
    'documents': const [
      {'type': 'government_id', 'status': 'approved'},
      {'type': 'selfie', 'status': 'rejected', 'note': 'Blurry photo'},
    ],
  });

  @override
  Future<List<Promo>> promos(AppRole role) async {
    if (failPromos) throw const NetworkFailure();
    return const [
      Promo(
        id: 'p1',
        kind: 'infomercial',
        title: 'How Byahe365 works',
        videoUrl: 'https://youtu.be/abc',
        local: true,
      ),
      Promo(id: 'p2', kind: 'ad', title: 'Helmet sale', body: '10% off'),
    ];
  }
}

Future<void> _pump(WidgetTester tester, WaitingRepository repo) async {
  tester.view.physicalSize = const Size(1080, 3000);
  addTearDown(tester.view.reset);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [waitingRepositoryProvider.overrideWithValue(repo)],
      child: MaterialApp(
        theme: buildByaheTheme(),
        home: const Scaffold(
          body: SingleChildScrollView(
            child: WaitingRoom(role: AppRole.deliveryRider),
          ),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows application status and the promos', (tester) async {
    await _pump(tester, _FakeWaiting());
    expect(find.text('Delivery rider application'), findsOneWidget);
    expect(find.text('2 of 3 documents sent'), findsOneWidget);
    expect(find.text('Needs a new copy'), findsOneWidget);
    expect(find.text('Blurry photo'), findsOneWidget);
    expect(find.text('Not sent'), findsOneWidget);
    expect(find.text('While you wait'), findsOneWidget);
    expect(find.text('Watch video'), findsOneWidget);
    expect(find.text('Near you'), findsOneWidget);
    expect(find.text('Helmet sale'), findsOneWidget);
  });

  testWidgets('promos failing to load hide quietly', (tester) async {
    await _pump(tester, _FakeWaiting(failPromos: true));
    expect(find.byKey(const Key('application-card')), findsOneWidget);
    expect(find.byKey(const Key('promo-feed')), findsNothing);
  });

  test('ad opens its link, infomercial opens its video', () {
    const ad = Promo(
      id: 'a',
      kind: 'ad',
      title: 't',
      linkUrl: 'https://x.test',
    );
    const video = Promo(
      id: 'v',
      kind: 'infomercial',
      title: 't',
      videoUrl: 'https://youtu.be/a',
      linkUrl: 'https://x.test',
    );
    expect(ad.opens, 'https://x.test');
    expect(video.opens, 'https://youtu.be/a');
  });
}
