import 'dart:async';

import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_auth/src/auth_config.dart';
import 'package:feature_auth/src/auth_redirect.dart';
import 'package:feature_auth/src/legal/legal_docs.dart';
import 'package:feature_auth/src/widgets.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:material_ui/material_ui.dart';

/// "Read our Terms and policies" text link, for the log-in page and Profile.
class LegalLink extends StatelessWidget {
  const LegalLink({super.key});

  @override
  Widget build(BuildContext context) => AuthSwitchLink(
    question: 'Read our',
    link: 'Terms and policies',
    cool: true,
    onTap: () => unawaited(context.push(AuthPaths.legal)),
  );
}

void openLegal(BuildContext context, LegalDoc doc) =>
    unawaited(context.push('${AuthPaths.legal}/${doc.slug}'));

/// List of the terms and policies of this app.
class LegalListScreen extends ConsumerWidget {
  const LegalListScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) => Scaffold(
    appBar: AppBar(
      leading: const _Back(AuthPaths.start),
      title: const Text('Terms and policies'),
    ),
    body: _Column(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 32),
        children: [
          for (final doc in LegalDoc.forApp(ref.watch(authConfigProvider).app))
            Padding(
              padding: const EdgeInsets.only(bottom: BSpace.md),
              child: BCard(
                key: Key('legal-${doc.slug}'),
                onTap: () => openLegal(context, doc),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        doc.title,
                        style: context.bText(14, weight: FontWeight.w700),
                      ),
                    ),
                    const SizedBox(width: BSpace.md),
                    FaIcon(
                      FontAwesomeIcons.chevronRight,
                      size: 12,
                      color: context.colors.s400,
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    ),
  );
}

/// One text, scrolled inside the app.
class LegalDocScreen extends StatefulWidget {
  const LegalDocScreen({required this.doc, super.key});

  final LegalDoc doc;

  @override
  State<LegalDocScreen> createState() => _LegalDocScreenState();
}

class _LegalDocScreenState extends State<LegalDocScreen> {
  late Future<LegalText> _text = _load();

  Future<LegalText> _load() async =>
      parseLegal(await rootBundle.loadString(widget.doc.asset));

  @override
  Widget build(BuildContext context) => Scaffold(
    appBar: AppBar(
      leading: const _Back(AuthPaths.legal),
      title: Text(widget.doc.title),
    ),
    body: FutureBuilder(
      future: _text,
      builder: (context, snap) {
        if (snap.hasError) {
          return ErrorView(
            message: 'Could not open this page.',
            onRetry: () async => setState(() => _text = _load()),
          );
        }
        final text = snap.data;
        if (text == null) return const LoadingView();
        return _Column(
          child: Scrollbar(
            child: ListView(
              primary: true,
              padding: const EdgeInsets.fromLTRB(20, 16, 20, 40),
              children: [
                if (text.draft) const _DraftNote(),
                for (final block in text.blocks) _Block(block),
              ],
            ),
          ),
        );
      },
    ),
  );
}

/// Back, also when the page was opened by its address (web).
class _Back extends StatelessWidget {
  const _Back(this.fallback);

  final String fallback;

  @override
  Widget build(BuildContext context) => BackButton(
    onPressed: () => context.canPop() ? context.pop() : context.go(fallback),
  );
}

/// Keeps lines readable on wide web pages.
class _Column extends StatelessWidget {
  const _Column({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) => SafeArea(
    child: Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: child,
      ),
    ),
  );
}

class _DraftNote extends StatelessWidget {
  const _DraftNote();

  @override
  Widget build(BuildContext context) => Container(
    key: const Key('legal-draft'),
    margin: const EdgeInsets.only(bottom: BSpace.lg),
    padding: const EdgeInsets.all(BSpace.md),
    decoration: BoxDecoration(
      color: context.colors.cream,
      borderRadius: BorderRadius.circular(12),
    ),
    child: Text(
      'Draft for testing. Details in [brackets] are added before launch.',
      style: context.bText(
        12,
        weight: FontWeight.w600,
        color: context.colors.orangeText,
      ),
    ),
  );
}

class _Block extends StatelessWidget {
  const _Block(this.block);

  final LegalBlock block;

  @override
  Widget build(BuildContext context) => switch (block) {
    LegalHeading(:final text) => Padding(
      padding: const EdgeInsets.only(top: BSpace.lg, bottom: BSpace.sm),
      child: Semantics(
        header: true,
        child: Text(text, style: context.bText(16, weight: FontWeight.w800)),
      ),
    ),
    LegalParagraph(:final text, marker: null) => Padding(
      padding: const EdgeInsets.only(bottom: 10),
      child: _Runs(text),
    ),
    LegalParagraph(:final text, :final marker?) => Padding(
      padding: const EdgeInsets.only(bottom: BSpace.sm),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 24, child: _Runs(marker)),
          Expanded(child: _Runs(text)),
        ],
      ),
    ),
    // A phone is too narrow for the columns: one card for each row.
    LegalTable(:final header, :final rows) => Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final row in rows)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(BSpace.md),
            decoration: BoxDecoration(
              border: Border.all(color: context.colors.s200),
              borderRadius: BorderRadius.circular(12),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                _Runs(row.first, bold: true),
                for (final (i, cell) in row.indexed.skip(1)) ...[
                  const SizedBox(height: 6),
                  Text(
                    header[i],
                    style: context.bText(
                      11,
                      weight: FontWeight.w700,
                      color: context.colors.s500,
                    ),
                  ),
                  _Runs(cell),
                ],
              ],
            ),
          ),
      ],
    ),
  };
}

/// Text with bold parts and links to the other texts.
class _Runs extends StatefulWidget {
  const _Runs(this.text, {this.bold = false});

  final String text;
  final bool bold;

  @override
  State<_Runs> createState() => _RunsState();
}

class _RunsState extends State<_Runs> {
  late final List<(LegalRun, TapGestureRecognizer?)> _runs = [
    for (final run in legalRuns(widget.text))
      (
        run,
        run.link == null
            ? null
            : (TapGestureRecognizer()
                ..onTap = () => openLegal(context, run.link!)),
      ),
  ];

  @override
  void dispose() {
    for (final (_, tap) in _runs) {
      tap?.dispose();
    }
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Text.rich(
    TextSpan(
      style: context.bText(
        14,
        height: 1.55,
        weight: widget.bold ? FontWeight.w700 : FontWeight.w500,
        color: context.colors.s700,
      ),
      children: [
        for (final (run, tap) in _runs)
          TextSpan(
            text: run.text,
            recognizer: tap,
            style: tap != null
                ? TextStyle(
                    fontWeight: FontWeight.w700,
                    color: context.colors.green,
                    decoration: TextDecoration.underline,
                  )
                : run.bold
                ? const TextStyle(fontWeight: FontWeight.w700)
                : null,
          ),
      ],
    ),
  );
}
