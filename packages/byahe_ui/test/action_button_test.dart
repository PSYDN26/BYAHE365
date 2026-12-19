import 'dart:async';

import 'package:byahe_ui/byahe_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap(Widget child) => MaterialApp(
  theme: buildByaheTheme(),
  home: Scaffold(body: Center(child: child)),
);

void main() {
  testWidgets('second tap while busy does not run the action again', (
    tester,
  ) async {
    var calls = 0;
    final done = Completer<void>();
    await tester.pumpWidget(
      _wrap(
        ActionButton(
          label: 'Place order',
          onPressed: () {
            calls++;
            return done.future;
          },
        ),
      ),
    );

    await tester.tap(find.byType(ActionButton));
    await tester.pump();
    await tester.tap(find.byType(ActionButton));
    await tester.pump();

    expect(calls, 1);
    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    done.complete();
    await tester.pumpAndSettle();
    expect(find.text('Place order'), findsOneWidget);

    await tester.tap(find.byType(ActionButton));
    await tester.pump();
    expect(calls, 2);
  });

  testWidgets('button unlocks after the action throws', (tester) async {
    var calls = 0;
    await tester.pumpWidget(
      _wrap(
        ActionButton(
          label: 'Save',
          onPressed: () async {
            calls++;
            throw StateError('network');
          },
        ),
      ),
    );
    await tester.tap(find.byType(ActionButton));
    await tester.pumpAndSettle();
    expect(tester.takeException(), isA<StateError>());
    await tester.tap(find.byType(ActionButton));
    await tester.pumpAndSettle();
    tester.takeException();
    expect(calls, 2);
  });

  testWidgets('null onPressed disables the button', (tester) async {
    await tester.pumpWidget(
      _wrap(const ActionButton(label: 'Off', onPressed: null)),
    );
    final button = tester.widget<FilledButton>(find.byType(FilledButton));
    expect(button.onPressed, isNull);
  });
}
