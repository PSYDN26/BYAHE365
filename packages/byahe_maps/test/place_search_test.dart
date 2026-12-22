import 'package:byahe_maps/byahe_maps.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

const _port = PlaceHit(
  id: 'w4',
  name: 'Calapan Port',
  subtitle: 'Ferry Terminal, Calapan City',
  point: LatLng(13.4280, 121.1960),
  distanceM: 2150,
);

Future<LatLng?> _open(WidgetTester tester, PlaceSearcher search) async {
  LatLng? picked;
  await tester.pumpWidget(
    MaterialApp(
      home: Builder(
        builder: (context) => Scaffold(
          body: TextButton(
            onPressed: () async => picked = await PinPickerScreen.open(
              context,
              placeSearch: search,
            ),
            child: const Text('open'),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.text('open'));
  await tester.pump();
  await tester.pump(const Duration(milliseconds: 400));
  return picked;
}

void main() {
  test('result row parses and formats distance', () {
    final hit = PlaceHit.fromRow(const {
      'id': 'n2',
      'name': 'Jollibee',
      'subtitle': 'Fast Food, Calapan City',
      'lat': 13.413,
      'lng': 121.179,
      'distance_m': 420,
    });
    expect(hit.point.latitude, 13.413);
    expect(hit.distanceText, '420 m');
    expect(_port.distanceText, '2.1 km');
  });

  testWidgets('search, pick a result, map moves, then use the spot', (
    tester,
  ) async {
    final queries = <String>[];
    LatLng? picked;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => Scaffold(
            body: TextButton(
              onPressed: () async => picked = await PinPickerScreen.open(
                context,
                placeSearch: (q, near) async {
                  queries.add(q);
                  return [_port];
                },
              ),
              child: const Text('open'),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await tester.enterText(find.byKey(const Key('place-search')), 'c');
    await tester.pump(const Duration(milliseconds: 400));
    expect(queries, isEmpty, reason: 'one letter does not search');
    await tester.enterText(find.byKey(const Key('place-search')), 'calapan p');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(queries, ['calapan p']);
    expect(find.text('Calapan Port'), findsOneWidget);
    expect(find.text('2.1 km'), findsOneWidget);
    expect(find.textContaining('OpenStreetMap'), findsWidgets);

    await tester.tap(find.byKey(const Key('place-hit-w4')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.byKey(const Key('pin-place-picked')), findsOneWidget);
    await tester.tap(find.byKey(const Key('pin-use-spot')));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(picked, isNotNull);
    expect(picked!.latitude, closeTo(13.4280, 0.0005));
    expect(picked!.longitude, closeTo(121.1960, 0.0005));
  });

  testWidgets('no match and errors fall back to moving the pin by hand', (
    tester,
  ) async {
    var fail = false;
    await _open(tester, (q, near) async {
      if (fail) throw Exception('offline');
      return const [];
    });
    await tester.enterText(find.byKey(const Key('place-search')), 'zzz');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.byKey(const Key('place-search-empty')), findsOneWidget);
    fail = true;
    await tester.enterText(find.byKey(const Key('place-search')), 'zzzz');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    expect(find.byKey(const Key('place-search-error')), findsOneWidget);
    expect(find.byKey(const Key('pin-use-spot')), findsOneWidget);
  });

  testWidgets('suggest and report actions reach the app', (tester) async {
    LatLng? suggestedAt;
    PlaceHit? reported;
    await tester.pumpWidget(
      MaterialApp(
        home: PinPickerScreen(
          initial: const LatLng(13.41, 121.18),
          placeSearch: (q, near) async => q == 'none' ? const [] : [_port],
          onSuggestPlace: (context, at) async => suggestedAt = at,
          onReportPlace: (context, hit) async => reported = hit,
        ),
      ),
    );
    await tester.pump();
    await tester.enterText(find.byKey(const Key('place-search')), 'calapan');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    await tester.tap(find.byKey(const Key('place-report-w4')));
    await tester.pump();
    expect(reported?.id, 'w4');
    await tester.enterText(find.byKey(const Key('place-search')), 'none');
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump();
    await tester.tap(find.byKey(const Key('place-suggest')));
    await tester.pump();
    expect(suggestedAt?.latitude, closeTo(13.41, 0.0001));
  });

  testWidgets('without a searcher there is no search field', (tester) async {
    await tester.pumpWidget(const MaterialApp(home: PinPickerScreen()));
    await tester.pump();
    expect(find.byKey(const Key('place-search')), findsNothing);
  });
}
