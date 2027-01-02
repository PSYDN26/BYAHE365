import 'package:byahe_core/byahe_core.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('build label names version, build and short commit', () {
    expect(
      BuildInfo.label(v: '0.1.0', b: '516240-608929b885c43c3d4365a73f'),
      'v0.1.0 · build 516240 · 608929b',
    );
    expect(BuildInfo.label(), 'vdev · build local');
  });
}
