import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_admin/feature_admin.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

class _Source implements RelayUsageSource {
  _Source({this.usage, this.error});
  final RelayUsage? usage;
  final AppFailure? error;

  @override
  Future<RelayUsage> load() async {
    if (error case final e?) throw e;
    return usage!;
  }
}

Future<void> _pump(WidgetTester tester, _Source s) async {
  await tester.pumpWidget(
    ProviderScope(
      overrides: [relayUsageSourceProvider.overrideWithValue(s)],
      child: MaterialApp(
        theme: buildByaheTheme(),
        home: const Scaffold(body: RelayUsageCard()),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

void main() {
  testWidgets('shows GB used of the free 1,000 GB', (tester) async {
    await _pump(
      tester,
      _Source(
        usage: const RelayUsage(
          configured: true,
          relay: true,
          month: 'December 2026',
          bytes: 2500000000,
          freeBytes: 1000000000000,
        ),
      ),
    );
    expect(find.text('2.5 GB of 1,000 GB free'), findsOneWidget);
    expect(find.textContaining('December 2026'), findsOneWidget);
  });

  testWidgets('says when usage is not set up', (tester) async {
    await _pump(
      tester,
      _Source(
        usage: const RelayUsage(
          configured: false,
          relay: false,
          month: 'December 2026',
          bytes: null,
          freeBytes: 1000000000000,
        ),
      ),
    );
    expect(find.byKey(const Key('relay-not-set')), findsOneWidget);
  });

  testWidgets('hidden for CSRs, retry on other errors', (tester) async {
    await _pump(
      tester,
      _Source(
        error: const RejectedFailure('no', code: 'not_allowed'),
      ),
    );
    expect(find.text('Call relay this month'), findsNothing);
    await _pump(tester, _Source(error: const NetworkFailure()));
    expect(find.text('Could not load relay usage.'), findsOneWidget);
  });
}
