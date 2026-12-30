import 'package:byahe_core/byahe_core.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

void main() {
  test('the long side is cut, standing or lying', () {
    expect(shortSideFor(4000, 3000, 800), 600);
    expect(shortSideFor(3000, 4000, 800), 600);
    expect(shortSideFor(640, 480, 800), 480);
    expect(shortSideFor(8000, 2, 800), 1);
  });

  testWidgets('a photo that fails to open is never silent', (tester) async {
    late BuildContext context;
    await tester.pumpWidget(
      MaterialApp(
        home: Scaffold(
          body: Builder(
            builder: (c) {
              context = c;
              return const SizedBox();
            },
          ),
        ),
      ),
    );
    final got = await pickOrTell<int>(
      context,
      () async => throw const RejectedFailure('Please choose a JPG or PNG.'),
    );
    await tester.pump();
    expect(got, isNull);
    expect(find.text('Please choose a JPG or PNG.'), findsOneWidget);
    expect(await pickOrTell<int>(context, () async => 7), 7);
  });
}
