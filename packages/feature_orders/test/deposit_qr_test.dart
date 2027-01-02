import 'package:feature_orders/feature_orders.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _FakeStores implements StoreRepository {
  DepositQr? current;
  final submitted = <(String, String, int)>[];

  @override
  Future<DepositQr?> depositQr(String storeId) async => current;

  @override
  Future<void> submitDepositQr(
    String storeId,
    List<int> bytes, {
    required String contentType,
    required String accountName,
  }) async {
    submitted.add((storeId, accountName, bytes.length));
    current = DepositQr(
      storeId: storeId,
      photoPath: '$storeId/qr-2.webp',
      accountName: accountName,
      status: QrStatus.pending,
    );
  }

  @override
  Future<String> depositQrUrl(String path) async =>
      'https://example.test/$path';

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

Widget _app(Widget child, List<dynamic> overrides) => ProviderScope(
  overrides: overrides.cast(),
  child: MaterialApp(
    home: Scaffold(body: SingleChildScrollView(child: child)),
  ),
);

void main() {
  testWidgets('customer sees the approved QR and account name', (tester) async {
    await tester.pumpWidget(
      _app(const DepositQrCard(orderId: 'o1'), [
        depositQrForOrderProvider.overrideWith(
          (ref, id) async =>
              (accountName: 'Juan Dela Cruz', url: 'https://example.test/q'),
        ),
      ]),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('deposit-qr-card')), findsOneWidget);
    expect(find.text('Account name: Juan Dela Cruz'), findsOneWidget);
  });

  testWidgets('no approved QR: customer is told to ask in chat', (
    tester,
  ) async {
    await tester.pumpWidget(
      _app(const DepositQrCard(orderId: 'o1'), [
        depositQrForOrderProvider.overrideWith((ref, id) async => null),
      ]),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('deposit-qr-none')), findsOneWidget);
    expect(find.text('How to pay the deposit'), findsOneWidget);
    expect(find.byKey(const Key('deposit-ask-store')), findsOneWidget);
  });

  testWidgets('merchant uploads a QR and it waits for review', (tester) async {
    final stores = _FakeStores();
    await tester.pumpWidget(
      _app(
        DepositQrSection(
          storeId: 's1',
          pickPhoto: () async => (bytes: [1, 2, 3], mimeType: 'image/webp'),
        ),
        [storeRepositoryProvider.overrideWithValue(stores)],
      ),
    );
    await tester.pump();
    await tester.pump();
    expect(find.byKey(const Key('deposit-qr-missing')), findsOneWidget);
    // Name is required first.
    await tester.tap(find.byKey(const Key('deposit-qr-upload')));
    await tester.pump();
    expect(stores.submitted, isEmpty);
    await tester.enterText(
      find.byKey(const Key('deposit-qr-name')),
      'Juan Dela Cruz',
    );
    await tester.tap(find.byKey(const Key('deposit-qr-upload')));
    await tester.pump();
    await tester.pump();
    await tester.pump();
    expect(stores.submitted, [('s1', 'Juan Dela Cruz', 3)]);
    expect(find.textContaining('Waiting for Byahe365 review'), findsOneWidget);
  });
}
