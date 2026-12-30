import 'dart:io';

import 'package:byahe_core/byahe_core.dart';
import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_auth/feature_auth.dart';
import 'package:feature_auth/src/legal/legal_docs.dart';
import 'package:feature_auth/testing.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

Future<void> _open(
  WidgetTester tester,
  String location, {
  ByaheApp app = ByaheApp.customer,
}) async {
  tester.view.physicalSize = const Size(1080, 2400);
  addTearDown(tester.view.reset);
  final config = AuthConfig(app: app, tagline: 't');
  await tester.pumpWidget(
    ProviderScope(
      overrides: [
        authRepositoryProvider.overrideWithValue(FakeAuthRepository()),
        authConfigProvider.overrideWithValue(config),
      ],
      child: MaterialApp.router(
        theme: buildByaheTheme(),
        routerConfig: GoRouter(
          initialLocation: location,
          redirect: (context, state) => authRedirect(
            location: state.uri.toString(),
            session: null,
            config: config,
            backendReady: true,
          ),
          routes: authRoutes(),
        ),
      ),
    ),
  );
  await tester.pump();
  await _settle(tester);
}

/// The texts are real files: let them load, then draw.
Future<void> _settle(WidgetTester tester) async {
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 100)),
  );
  await tester.pumpAndSettle();
}

/// Taps a link inside a longer text.
Future<void> _tapLink(WidgetTester tester, String text) async {
  final range = find.textRange.ofSubstring(text);
  await tester.ensureVisible(
    find.textContaining(text, findRichText: true).first,
  );
  await tester.pumpAndSettle();
  await tester.tapOnText(range);
  await tester.pump();
  await _settle(tester);
}

String _plain(String text) => legalRuns(text).map((r) => r.text).join();

void main() {
  // A text cached by an earlier test never arrives in the next one.
  setUp(rootBundle.clear);

  for (final doc in LegalDoc.values) {
    test('${doc.title}: the app has the text of docs/legal', () {
      String read(String path) =>
          File(path).readAsStringSync().replaceAll('\r\n', '\n');
      expect(
        read('assets/legal/${doc.slug}.md'),
        read('../../docs/legal/${doc.source}.md'),
        reason: 'Run: python3 tools/legal_sync.py',
      );
    });

    test('${doc.title}: no marks are left in the text', () {
      final text = parseLegal(
        File('assets/legal/${doc.slug}.md').readAsStringSync(),
      );
      expect(text.blocks.length, greaterThan(10));
      final shown = [
        for (final b in text.blocks)
          ...switch (b) {
            LegalHeading(:final text) => [text],
            LegalParagraph(:final text) => [_plain(text)],
            LegalTable(:final header, :final rows) => [
              ...header,
              for (final row in rows) ...row.map(_plain),
            ],
          },
      ];
      for (final line in shown) {
        expect(line, isNot(matches(r'\*\*|\[\[|^#|^\||\\|`')));
      }
      for (final t in text.blocks.whereType<LegalTable>()) {
        for (final row in t.rows) {
          expect(row.length, t.header.length, reason: '$row');
        }
      }
    });
  }

  testWidgets('log in page: read the terms without an account', (tester) async {
    await _open(tester, AuthPaths.signIn);
    await _tapLink(tester, 'Terms and policies');
    expect(find.text('Rider Partner Agreement'), findsNothing);
    await tester.tap(find.byKey(const Key('legal-terms')));
    await tester.pump();
    await _settle(tester);
    expect(find.byKey(const Key('legal-draft')), findsOneWidget);
    expect(find.text('1. What Byahe365 is'), findsOneWidget);
    // Scrolls to the end inside the app.
    await tester.scrollUntilVisible(
      find.text('12. Contact'),
      600,
      scrollable: find.byType(Scrollable).first,
    );
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Log in to your Byahe365 account'), findsOneWidget);
  });

  testWidgets('sign-up links open in the app and keep the form', (
    tester,
  ) async {
    await _open(tester, AuthPaths.signUp);
    await tester.enterText(find.byType(TextFormField).first, 'Juan Dela Cruz');
    await _tapLink(tester, 'Privacy Policy');
    expect(find.text('1. Who is responsible'), findsOneWidget);
    await tester.tap(find.byType(BackButton));
    await tester.pumpAndSettle();
    expect(find.text('Juan Dela Cruz'), findsOneWidget);
  });

  testWidgets('a link inside a text opens the other text', (tester) async {
    await _open(tester, '${AuthPaths.legal}/terms');
    await _tapLink(tester, 'Community Rules');
    expect(find.text('Be respectful'), findsOneWidget);
  });

  testWidgets('partner agreements are listed where they apply', (tester) async {
    await _open(tester, AuthPaths.legal, app: ByaheApp.partner);
    expect(find.text('Rider Partner Agreement'), findsOneWidget);
    expect(find.text('Merchant Agreement'), findsNothing);
    await _open(tester, '${AuthPaths.legal}/nothing', app: ByaheApp.web);
    expect(find.text('Merchant Agreement'), findsOneWidget);
    expect(find.text('Data Processing Agreement'), findsOneWidget);
  });

  test('signed-in accounts may read them in every state', () {
    for (final status in AccountStatus.values) {
      expect(
        authRedirect(
          location: '${AuthPaths.legal}/privacy',
          session: AuthSession(
            userId: 'u',
            role: AppRole.customer,
            status: status,
          ),
          config: const AuthConfig(app: ByaheApp.partner, tagline: 't'),
          backendReady: true,
        ),
        isNull,
      );
    }
  });
}
