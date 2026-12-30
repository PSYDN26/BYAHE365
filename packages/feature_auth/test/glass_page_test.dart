import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_auth/feature_auth.dart';
import 'package:feature_auth/src/screens.dart';
import 'package:feature_auth/testing.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _open(
  WidgetTester tester,
  Size size, {
  ByaheApp app = ByaheApp.customer,
  BrandMark mark = BrandMark.standard,
  double textScale = 1,
}) async {
  tester.view
    ..devicePixelRatio = 1
    ..physicalSize = size;
  addTearDown(tester.view.reset);
  tester.platformDispatcher.textScaleFactorTestValue = textScale;
  addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        backendStatusProvider.overrideWithValue(BackendStatus.ready),
        authConfigProvider.overrideWithValue(
          AuthConfig(app: app, tagline: 'Test'),
        ),
        authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
        authSpotsProvider.overrideWith((ref) async => kSignInSpots),
      ],
      child: BrandScope(
        mark: mark,
        child: MaterialApp(
          theme: buildByaheTheme(),
          home: const SignInScreen(),
        ),
      ),
    ),
  );
  await tester.pumpAndSettle();
}

Finder _asset(String name) => find.byWidgetPredicate(
  (w) =>
      w is Image &&
      w.image is AssetImage &&
      (w.image as AssetImage).assetName.endsWith(name),
);

bool _card(WidgetTester tester) =>
    tester.widget<GlassScope>(find.byType(GlassScope)).card;

void main() {
  testWidgets('phone: sheet from below, logo over its edge', (tester) async {
    await _open(tester, const Size(390, 844));
    expect(_card(tester), isFalse);
    expect(_asset('byahe365-logo-outline.webp'), findsOneWidget);
    expect(_asset('byahe365-wordmark-outline.webp'), findsOneWidget);
    final glass = tester.getRect(find.byType(BackdropFilter));
    final logo = tester.getRect(find.byType(LogoMark));
    expect(logo.top, lessThan(glass.top));
    expect(logo.bottom, greaterThan(glass.top));
    // The whole form is in view without scrolling.
    expect(
      tester.getRect(find.textContaining('Terms and policies')).bottom,
      lessThanOrEqualTo(844),
    );
  });

  testWidgets('web landscape: see-through card on the right', (tester) async {
    await _open(tester, const Size(1440, 810), app: ByaheApp.web);
    expect(_card(tester), isTrue);
    final glass = tester.getRect(find.byType(BackdropFilter));
    expect(glass.left, greaterThan(1440 * 0.6));
    expect(glass.right, lessThan(1440));
    expect(find.text('Staff? Log in with email'), findsOneWidget);
  });

  testWidgets('Terms and policies link is teal, not orange', (tester) async {
    Color? link() {
      final text = tester.widget<Text>(
        find.textContaining('Terms and policies'),
      );
      final span = text.textSpan! as TextSpan;
      return span.children!.single.style!.color;
    }

    await _open(tester, const Size(390, 844));
    expect(link(), BColors.green);
    await _open(tester, const Size(1440, 810));
    expect(link(), BColors.sidebarEnd);
  });

  testWidgets('rider app keeps the helmet mark, outlined', (tester) async {
    await _open(
      tester,
      const Size(390, 844),
      app: ByaheApp.partner,
      mark: BrandMark.rider,
    );
    expect(_asset('byahe365-rider-logo-outline.webp'), findsOneWidget);
  });

  for (final size in const [
    Size(320, 568),
    Size(844, 390),
    Size(800, 1280),
    Size(1024, 768),
    Size(2560, 1080),
  ]) {
    testWidgets('fits $size, also with large text', (tester) async {
      await _open(tester, size, app: ByaheApp.web, textScale: 1.5);
      expect(tester.takeException(), isNull);
      await tester.ensureVisible(find.textContaining('Terms and policies'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Staff? Log in with email'));
      await tester.pumpAndSettle();
      expect(find.byKey(const Key('staff-email')), findsOneWidget);
    });
  }
}
