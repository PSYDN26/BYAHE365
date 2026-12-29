import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

// B365-074: the person who books can be the sender or the recipient, so no
// text on the booking page says that they are the sender.
void main() {
  testWidgets('the payer is Sender or Recipient, never "me"', (tester) async {
    tester.view.physicalSize = const Size(400, 2400);
    tester.view.devicePixelRatio = 1;
    addTearDown(tester.view.reset);
    await tester.pumpWidget(
      ProviderScope(
        overrides: [myCodEligibleProvider.overrideWith((ref) async => true)],
        child: MaterialApp.router(
          theme: buildByaheTheme(),
          routerConfig: GoRouter(
            routes: [
              GoRoute(path: '/', builder: (_, _) => const ExpressScreen()),
            ],
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('Sender'), findsOneWidget);
    expect(find.text('Recipient'), findsOneWidget);
    expect(find.textContaining('(me)'), findsNothing);
    expect(find.textContaining('you sending'), findsNothing);

    expect(find.text('Cash · sender'), findsOneWidget);
    await tester.tap(find.text('Recipient'));
    await tester.pump();
    expect(find.text('Cash · recipient'), findsOneWidget);
  });
}
