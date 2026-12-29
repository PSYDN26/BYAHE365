import 'package:byahe_partner/src/home/home_screen.dart';
import 'package:feature_orders/feature_orders.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  test('a job alert opens the Jobs tab, also the same alert twice', () {
    final c = ProviderContainer.test(
      overrides: [riderPoolProvider.overrideWith((ref) => const [])],
    )..listen(homeTabProvider, (_, _) {});
    for (var i = 0; i < 2; i++) {
      c.read(homeTabProvider.notifier).show(0);
      c.read(wantedJobProvider.notifier).open('o1');
      expect(c.read(homeTabProvider), HomeTab.jobs);
    }
  });
}
