import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_customer/src/app/app.dart';
import 'package:feature_auth/feature_auth.dart';
import 'package:flutter/widgets.dart' show Key;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';

void main() {
  testWidgets('start screen opens offline and goes to home', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          appEnvProvider.overrideWithValue(
            const AppEnv(
              stage: Stage.dev,
              supabaseUrl: '',
              supabasePublishableKey: '',
            ),
          ),
          backendStatusProvider.overrideWithValue(BackendStatus.notConfigured),
          authConfigProvider.overrideWithValue(
            const AuthConfig(app: ByaheApp.customer, tagline: 't'),
          ),
        ],
        child: const CustomerApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Offline preview (no backend key)'), findsOneWidget);

    await tester.ensureVisible(find.byKey(const Key('welcome-log-in')));
    await tester.tap(find.byKey(const Key('welcome-log-in')));
    await tester.pumpAndSettle();
    expect(find.text('Offline preview (no backend key)'), findsNothing);
  });
}
