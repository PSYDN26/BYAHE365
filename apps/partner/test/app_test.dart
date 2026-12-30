import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_partner/src/app/app.dart';
import 'package:feature_auth/feature_auth.dart';
import 'package:flutter/widgets.dart' show AssetImage, Image, Key;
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
            const AuthConfig(app: ByaheApp.partner, tagline: 't'),
          ),
        ],
        child: const PartnerApp(),
      ),
    );
    await tester.pumpAndSettle();
    expect(find.text('Offline preview (no backend key)'), findsOneWidget);
    expect(
      find.byWidgetPredicate(
        (w) =>
            w is Image &&
            w.image is AssetImage &&
            (w.image as AssetImage).assetName.endsWith(
              'byahe365-rider-logo-gradient.webp',
            ),
      ),
      findsOneWidget,
    );

    await tester.ensureVisible(find.byKey(const Key('welcome-log-in')));
    await tester.tap(find.byKey(const Key('welcome-log-in')));
    await tester.pumpAndSettle();
    expect(find.text('Offline preview (no backend key)'), findsNothing);
  });
}
