import 'package:byahe_ui/byahe_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  testWidgets('test builds show the build label; production shows none', (
    tester,
  ) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: StageBanner(
          label: 'staging',
          buildLabel: 'v0.1.0 · build 9 · abc1234',
          child: Scaffold(),
        ),
      ),
    );
    expect(find.text('v0.1.0 · build 9 · abc1234'), findsOneWidget);
    expect(find.text('STAGING'), findsOneWidget);
    // Bottom-left, not a top-right ribbon over the profile picture.
    expect(
      find.byWidgetPredicate((w) => w is Banner && w.message == 'STAGING'),
      findsNothing,
    );
    final at = tester.getTopLeft(find.byKey(const Key('stage-tag')));
    final size = tester.getSize(find.byType(Scaffold));
    expect(at.dx, lessThan(20));
    expect(at.dy, greaterThan(size.height / 2));

    await tester.pumpWidget(
      const MaterialApp(
        home: StageBanner(
          label: null,
          buildLabel: 'v0.1.0 · build 9 · abc1234',
          child: Scaffold(),
        ),
      ),
    );
    expect(find.byKey(const Key('build-tag')), findsNothing);
    expect(find.text('STAGING'), findsNothing);
  });
}
