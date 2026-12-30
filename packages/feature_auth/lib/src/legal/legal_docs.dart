import 'package:byahe_core/byahe_core.dart';

/// The public terms and policies, bundled with the apps so that they open
/// without internet and without an account.
///
/// The master texts are in docs/legal. After a change there, run
/// `python3 tools/legal_sync.py`.
enum LegalDoc {
  terms('terms', 'Terms of Service', '01 Terms of Service'),
  privacy('privacy', 'Privacy Policy', '02 Privacy Policy'),
  communityRules('community-rules', 'Community Rules', '05 Community Rules'),
  refunds(
    'refunds',
    'Cancellation, Refund and Deposit Policy',
    '06 Cancellation, Refund and Deposit Policy',
  ),
  riderAgreement(
    'rider-agreement',
    'Rider Partner Agreement',
    '03 Rider Partner Agreement',
  ),
  merchantAgreement(
    'merchant-agreement',
    'Merchant Agreement',
    '04 Merchant Agreement',
  ),
  dataProcessing(
    'data-processing',
    'Data Processing Agreement',
    '07 Data Processing Agreement',
  );

  const LegalDoc(this.slug, this.title, this.source);

  /// Page address (`/legal/<slug>`) and asset name.
  final String slug;
  final String title;

  /// File name in docs/legal, also the target of `[[links]]` in the texts.
  final String source;

  String get asset => 'packages/feature_auth/assets/legal/$slug.md';

  static LegalDoc? bySlug(String? slug) =>
      values.where((d) => d.slug == slug).firstOrNull;

  static LegalDoc? bySource(String source) =>
      values.where((d) => d.source == source).firstOrNull;

  /// What this app lists. Partner agreements show only where they apply.
  static List<LegalDoc> forApp(ByaheApp app) => [
    terms,
    privacy,
    communityRules,
    refunds,
    if (app == ByaheApp.partner) riderAgreement,
    if (app == ByaheApp.web) ...[merchantAgreement, dataProcessing],
  ];
}

/// One piece of a legal text.
sealed class LegalBlock {
  const LegalBlock();
}

class LegalHeading extends LegalBlock {
  const LegalHeading(this.text);
  final String text;
}

class LegalParagraph extends LegalBlock {
  const LegalParagraph(this.text, {this.marker});
  final String text;

  /// A bullet or a number in front of a list item.
  final String? marker;
}

class LegalTable extends LegalBlock {
  const LegalTable(this.header, this.rows);
  final List<String> header;
  final List<List<String>> rows;
}

class LegalText {
  const LegalText({required this.draft, required this.blocks});

  /// The file still says DRAFT: the reader tells people so.
  final bool draft;
  final List<LegalBlock> blocks;
}

final _numbered = RegExp(r'^(\d+\.) (.+)$');

/// Reads the small part of Markdown that the texts in docs/legal use:
/// headings, one-line paragraphs, lists and tables.
LegalText parseLegal(String source) {
  var lines = source.replaceAll('\r\n', '\n').split('\n');
  var draft = false;
  if (lines.first == '---') {
    final end = lines.indexOf('---', 1);
    draft = lines
        .sublist(1, end)
        .any((l) => l.startsWith('status:') && l.contains('DRAFT'));
    lines = lines.sublist(end + 1);
  }
  final blocks = <LegalBlock>[];
  for (var i = 0; i < lines.length; i++) {
    final line = lines[i].trim();
    // The title is in the app bar.
    if (line.isEmpty || line.startsWith('# ')) continue;
    if (line.startsWith('## ')) {
      blocks.add(LegalHeading(line.substring(3)));
    } else if (line.startsWith('|')) {
      final table = <List<String>>[];
      for (; i < lines.length && lines[i].trim().startsWith('|'); i++) {
        final row = lines[i].trim();
        // "\|" is a bar inside a cell, not the end of it.
        table.add([
          for (final cell
              in row
                  .substring(1, row.length - (row.endsWith('|') ? 1 : 0))
                  .split(RegExp(r'(?<!\\)\|')))
            cell.trim(),
        ]);
      }
      i--;
      // The second line only draws the ruler.
      blocks.add(LegalTable(table.first, table.skip(2).toList()));
    } else if (line.startsWith('- ')) {
      blocks.add(LegalParagraph(line.substring(2), marker: '•'));
    } else if (_numbered.firstMatch(line) case final m?) {
      blocks.add(LegalParagraph(m[2]!, marker: m[1]));
    } else {
      blocks.add(LegalParagraph(line));
    }
  }
  return LegalText(draft: draft, blocks: blocks);
}

/// A run of text inside a block: plain, bold, or a link to another text.
typedef LegalRun = ({String text, bool bold, LegalDoc? link});

final _inline = RegExp(r'\*\*(.+?)\*\*|\[\[([^\]|]+)(?:\\?\|([^\]]+))?\]\]');

List<LegalRun> legalRuns(String text) {
  final runs = <LegalRun>[];
  var at = 0;
  void plain(int to) {
    if (to > at) {
      runs.add((text: text.substring(at, to), bold: false, link: null));
    }
  }

  for (final m in _inline.allMatches(text)) {
    plain(m.start);
    if (m[1] case final bold?) {
      runs.add((text: bold, bold: true, link: null));
    } else {
      runs.add((
        text: m[3] ?? m[2]!,
        bold: false,
        link: LegalDoc.bySource(m[2]!.replaceAll(r'\', '')),
      ));
    }
    at = m.end;
  }
  plain(text.length);
  return runs;
}
