import 'package:flutter_test/flutter_test.dart';
import 'package:byahe365_prototype/data/mock.dart';
import 'package:byahe365_prototype/geo/roads.dart';

void main() {
  test('first route is never longer than any option, for every shop and address', () {
    var n = 0, faster = 0;
    for (final r in restaurants) {
      for (final a in addresses) {
        final opts = RoadNet.I.routes(r.location, a.pin);
        for (final o in opts) {
          expect(opts.first.km, lessThanOrEqualTo(o.km + 1e-9), reason: '${r.name} -> ${a.label}: ${o.label}');
        }
        if (opts.any((o) => o.label == 'Faster road')) faster++;
        n++;
      }
    }
    // ignore: avoid_print
    print('checked $n trips, $faster had a separate faster road');
  });
}
