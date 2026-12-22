import 'dart:typed_data';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_maps/byahe_maps.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeRepo implements PlaceSuggestionRepository {
  final sent = <Map<String, Object?>>[];
  final reports = <(String, String)>[];
  AppFailure? failWith;

  @override
  Future<void> suggest({
    required String name,
    required String category,
    required LatLng at,
    String? landmark,
    ({Uint8List bytes, String mimeType})? photo,
    LatLng? gps,
  }) async {
    if (failWith != null) throw failWith!;
    sent.add({
      'name': name,
      'category': category,
      'landmark': landmark,
      'photo': photo?.bytes.length,
      'gps': gps,
    });
  }

  @override
  Future<void> report(PlaceHit hit, String reason, {String? note}) async =>
      reports.add((hit.id, reason));

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _Gps implements LocationSource {
  @override
  Future<LocationResult> current() async =>
      const LocationFix(LatLng(13.4021, 121.1721), accuracyM: 6);

  @override
  Future<bool> openSettings(LocationProblemKind kind) async => true;
}

Widget _wrap(Widget child, _FakeRepo repo) => ProviderScope(
  overrides: [placeSuggestionRepositoryProvider.overrideWithValue(repo)],
  child: MaterialApp(home: child),
);

void main() {
  testWidgets('suggest: name and type needed, then sent with GPS and photo', (
    tester,
  ) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = _FakeRepo();
    await tester.pumpWidget(
      _wrap(
        SuggestPlaceScreen(
          at: const LatLng(13.402, 121.172),
          locationSource: _Gps(),
          pickPhoto: () async =>
              (bytes: Uint8List.fromList([1, 2, 3]), mimeType: 'image/webp'),
        ),
        repo,
      ),
    );
    await tester.pump();
    await tester.tap(find.byKey(const Key('suggest-send')));
    await tester.pump();
    expect(find.text('Please type the place name.'), findsOneWidget);
    await tester.enterText(
      find.byKey(const Key('suggest-name')),
      'Kape ni Juan',
    );
    await tester.tap(find.byKey(const Key('suggest-send')));
    await tester.pump();
    expect(find.text('Please pick a type of place.'), findsOneWidget);
    await tester.tap(find.byKey(const Key('suggest-category')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Café').last);
    await tester.pumpAndSettle();
    await tester.enterText(
      find.byKey(const Key('suggest-landmark')),
      'Beside the chapel',
    );
    await tester.tap(find.byKey(const Key('suggest-photo')));
    await tester.pump();
    expect(find.text('Photo added'), findsOneWidget);
    await tester.tap(find.byKey(const Key('suggest-send')));
    await tester.pump();
    await tester.pump();
    expect(repo.sent.single['name'], 'Kape ni Juan');
    expect(repo.sent.single['category'], 'cafe');
    expect(repo.sent.single['photo'], 3);
    expect(repo.sent.single['gps'], isNotNull);
    expect(find.byKey(const Key('suggest-sent')), findsOneWidget);
  });

  testWidgets('server refusal is shown', (tester) async {
    tester.view.physicalSize = const Size(800, 1600);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    final repo = _FakeRepo()
      ..failWith = const RejectedFailure('You reached 10 suggestions today.');
    await tester.pumpWidget(
      _wrap(
        SuggestPlaceScreen(
          at: const LatLng(13.402, 121.172),
          locationSource: _Gps(),
        ),
        repo,
      ),
    );
    await tester.enterText(find.byKey(const Key('suggest-name')), 'Kape');
    await tester.tap(find.byKey(const Key('suggest-category')));
    await tester.pumpAndSettle();
    await tester.tap(find.text('Landmark').last);
    await tester.pumpAndSettle();
    await tester.tap(find.byKey(const Key('suggest-send')));
    await tester.pump();
    await tester.pump();
    expect(find.text('You reached 10 suggestions today.'), findsOneWidget);
  });

  testWidgets('report: pick a reason and send', (tester) async {
    final repo = _FakeRepo();
    await tester.pumpWidget(
      _wrap(
        const Scaffold(
          body: ReportPlaceSheet(
            hit: PlaceHit(
              id: 'n3',
              name: 'Calapan Public Market',
              point: LatLng(13.414, 121.179),
            ),
          ),
        ),
        repo,
      ),
    );
    await tester.tap(find.byKey(const Key('report-send')));
    await tester.pump();
    expect(find.byKey(const Key('report-error')), findsOneWidget);
    await tester.tap(find.byKey(const Key('report-closed')));
    await tester.pump();
    await tester.tap(find.byKey(const Key('report-send')));
    await tester.pump();
    expect(repo.reports, [('n3', 'closed')]);
  });
}
