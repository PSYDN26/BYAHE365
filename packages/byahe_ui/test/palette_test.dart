import 'dart:math' as math;

import 'package:byahe_ui/byahe_ui.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

double _contrast(Color a, Color b) {
  final x = a.computeLuminance() + 0.05;
  final y = b.computeLuminance() + 0.05;
  return math.max(x, y) / math.min(x, y);
}

void main() {
  const c = BPalette.dark;

  test('dark mode text is readable (4.5:1) on every surface it is used on', () {
    final pairs = <String, (Color, List<Color>)>{
      for (final (name, text) in [
        ('s900', c.s900),
        ('s700', c.s700),
        ('s600', c.s600),
        ('s500', c.s500),
        ('muted', c.muted),
        ('green', c.green),
        ('orangeText', c.orangeText),
        ('danger', c.danger),
      ])
        name: (text, [c.bg, c.surface, c.s50, c.s100, c.cream, c.mint]),
      's400': (c.s400, [c.bg, c.surface, c.s50]),
      'greenDark': (c.greenDark, [c.mint]),
      'okText': (c.okText, [c.okBg, c.okSoft]),
      'danger tags': (c.danger, [c.dangerBg, c.dangerSoft, c.cream]),
      'dangerText': (c.dangerText, [c.dangerSoft]),
      'warmText': (c.warmText, [c.warmSoft, c.warmBg]),
      'white': (Colors.white, [c.fill, c.snack]),
    };
    for (final e in pairs.entries) {
      for (final bg in e.value.$2) {
        expect(
          _contrast(e.value.$1, bg),
          greaterThanOrEqualTo(4.5),
          reason: '${e.key} on $bg',
        );
      }
    }
  });

  testWidgets('screens follow the theme and stay light without one', (
    tester,
  ) async {
    late BPalette seen;
    late Color? text;
    final probe = Builder(
      builder: (context) {
        seen = context.colors;
        text = context.bText(12).color;
        return const SizedBox.shrink();
      },
    );
    await tester.pumpWidget(MaterialApp(home: probe));
    expect(seen, BPalette.light);
    expect(text, BColors.s900);

    await tester.pumpWidget(
      MaterialApp(theme: buildByaheTheme(BPalette.dark), home: probe),
    );
    await tester.pumpAndSettle();
    expect(seen, BPalette.dark);
    expect(text, BPalette.dark.s900);
  });
}
