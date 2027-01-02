import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_admin/feature_admin.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakePromos implements PromoAdminRepository {
  final saved = <PromoDraft>[];
  final toggled = <String>[];
  final rows = <PromoRow>[
    const PromoRow(
      id: 'p1',
      kind: 'infomercial',
      title: 'How Byahe365 works',
      videoUrl: 'https://youtu.be/abc',
      audience: {AppRole.merchant},
      isActive: true,
      sort: 0,
      areaId: 1,
    ),
  ];

  @override
  Future<List<PromoRow>> list() async => rows;

  @override
  Future<List<(int, String)>> areas() async => const [(1, 'Calapan City')];

  @override
  Future<void> save(PromoDraft d, {PromoRow? old}) async => saved.add(d);

  @override
  Future<void> setActive(String id, {required bool active}) async =>
      toggled.add('$id:$active');

  @override
  Future<void> delete(PromoRow p) async => rows.remove(p);
}

Future<_FakePromos> _pump(WidgetTester tester) async {
  tester.view.physicalSize = const Size(1600, 2400);
  addTearDown(tester.view.reset);
  final fake = _FakePromos();
  await tester.pumpWidget(
    ProviderScope(
      overrides: [promoAdminRepositoryProvider.overrideWithValue(fake)],
      child: MaterialApp(
        theme: buildByaheTheme(),
        home: const Scaffold(body: PromoAdmin()),
      ),
    ),
  );
  await tester.pumpAndSettle();
  return fake;
}

void main() {
  testWidgets('lists promos with audience and area, toggles active', (
    tester,
  ) async {
    final fake = await _pump(tester);
    expect(find.text('How Byahe365 works'), findsOneWidget);
    expect(find.text('Infomercial · Merchants · Calapan City'), findsOneWidget);
    await tester.tap(find.byKey(const Key('promo-active-p1')));
    await tester.pumpAndSettle();
    expect(fake.toggled, ['p1:false']);
  });

  testWidgets('new infomercial needs a supported video link', (tester) async {
    final fake = await _pump(tester);
    await tester.tap(find.byKey(const Key('promo-add')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Infomercial'));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('promo-title')), 'Join us');
    await tester.enterText(
      find.byKey(const Key('promo-video')),
      'https://evil.example.com/v.mp4',
    );
    await tester.tap(find.byKey(const Key('promo-save')));
    await tester.pumpAndSettle();
    expect(
      find.text('Use a YouTube, Facebook, Vimeo or TikTok link.'),
      findsOneWidget,
    );
    await tester.enterText(
      find.byKey(const Key('promo-video')),
      'https://www.youtube.com/watch?v=abc123',
    );
    await tester.tap(find.byKey(const Key('promo-save')));
    await tester.pumpAndSettle();
    expect(fake.saved.single.kind, 'infomercial');
    expect(fake.saved.single.audience, {
      AppRole.deliveryRider,
      AppRole.merchant,
    });
  });

  testWidgets('an ad without a picture is refused', (tester) async {
    final fake = await _pump(tester);
    await tester.tap(find.byKey(const Key('promo-add')));
    await tester.pumpAndSettle();
    await tester.enterText(find.byKey(const Key('promo-title')), 'Sale');
    await tester.tap(find.byKey(const Key('promo-save')));
    await tester.pumpAndSettle();
    expect(find.text('An ad needs a picture.'), findsOneWidget);
    expect(fake.saved, isEmpty);
  });

  test('video link rule matches the server', () {
    expect(promoVideoPattern.hasMatch('https://youtu.be/abc'), isTrue);
    expect(promoVideoPattern.hasMatch('https://fb.watch/xyz/'), isTrue);
    expect(promoVideoPattern.hasMatch('http://youtu.be/abc'), isFalse);
    expect(
      promoVideoPattern.hasMatch('https://youtube.com.evil.test/x'),
      isFalse,
    );
  });
}
