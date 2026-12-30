import 'package:byahe_ui/byahe_ui.dart';
import 'package:material_ui/material_ui.dart';

/// Why the automatic check stopped, in plain words. Same codes as
/// `kyc_private.staff_reasons` and `core.kyc_save_face_check`.
String faceReasonText(String code) => switch (code) {
  'off' => 'The automatic check is off',
  'score' => 'The face score is not high enough to pass',
  'same' => 'The pictures inside the live selfie may not be one person',
  'steps' => 'A live step was skipped or not clear',
  'colors' => 'The screen color did not show clearly on the face or eyes',
  'no_colors' => 'The screen color did not show on the face',
  'asked_staff' =>
    'The person can not do the color test and asked for a video call',
  'photo' => 'The ID photo may be blurry or too dark, or was not checked',
  'name' => 'The name on the ID was not read or does not match',
  'age' => 'The age was not read or is under 18',
  'expired' => 'The ID looks expired',
  'id_unread' => 'The ID number could not be read from the photo',
  'id_used' => 'Another account uses this ID number',
  'id_banned' => 'This ID number is banned',
  'sent_back' => 'Staff sent a paper back as suspicious, or without a reason',
  'phone' => 'Not confirmed as a real phone with our real app',
  'ban' => 'This person or number has a ban',
  'number' => 'This number had another account or deletion',
  'no_face_id' => 'No clear face on the ID photo',
  'no_face_selfie' => 'No clear single face in the selfie',
  'mismatch' => 'The faces look different',
  'tries' => 'Too many failed tries today, so staff decide',
  _ => code,
};

/// The face check of one person, for the reviewer. [face] is the `face`
/// object of the review queue.
class FaceCheckCard extends StatelessWidget {
  const FaceCheckCard({required this.face, super.key});

  final Map<String, dynamic> face;

  @override
  Widget build(BuildContext context) {
    final score = face['score'] as num?;
    final reasons = (face['reasons'] as List<dynamic>? ?? const [])
        .cast<String>();
    final rows = (face['table'] as List<dynamic>? ?? const [])
        .cast<Map<String, dynamic>>();
    final passed = face['result'] == 'pass';
    return BCard(
      key: const Key('face-check'),
      padding: const EdgeInsets.all(12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  score == null
                      ? 'No face score'
                      : 'Face score ${score.toStringAsFixed(2)}',
                  style: context.bText(15, weight: FontWeight.w800),
                ),
              ),
              Tag(
                passed ? 'Passed' : 'Your decision',
                background: passed ? context.colors.okBg : context.colors.cream,
                foreground: passed
                    ? context.colors.okText
                    : context.colors.orangeText,
                size: 10,
              ),
            ],
          ),
          for (final r in reasons)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text(
                '• ${faceReasonText(r)}',
                style: context.bText(12, color: context.colors.s600),
              ),
            ),
          if (rows.isNotEmpty) ...[
            const SizedBox(height: BSpace.sm),
            _CheckTable(rows: rows),
          ],
          const SizedBox(height: 4),
          Text(
            'The score helps you. It does not prove that the ID is real.',
            style: context.bText(11, color: context.colors.s500),
          ),
        ],
      ),
    );
  }
}

/// Every check in one table: what, result, what is needed, and the outcome.
/// The rows come from `kyc_private.check_table`.
class _CheckTable extends StatelessWidget {
  const _CheckTable({required this.rows});

  final List<Map<String, dynamic>> rows;

  @override
  Widget build(BuildContext context) {
    final line = BorderSide(color: context.colors.s100);
    Widget cell(String text, {bool head = false, bool strong = false}) =>
        Padding(
          padding: const EdgeInsets.fromLTRB(0, 6, 6, 6),
          child: Text(
            text,
            style: context.bText(
              12,
              weight: head || strong ? FontWeight.w700 : FontWeight.w500,
              color: head ? context.colors.s500 : context.colors.s700,
            ),
          ),
        );
    return Table(
      key: const Key('check-table'),
      columnWidths: const {
        0: FlexColumnWidth(9),
        1: FlexColumnWidth(7),
        2: FlexColumnWidth(7),
        3: FixedColumnWidth(68),
      },
      defaultVerticalAlignment: TableCellVerticalAlignment.middle,
      border: TableBorder(horizontalInside: line, top: line, bottom: line),
      children: [
        TableRow(
          children: [
            for (final h in ['Check', 'Result', 'Needed', 'Outcome'])
              cell(h, head: true),
          ],
        ),
        for (final r in rows)
          if (checkRowText(r) case final t?)
            TableRow(
              key: ValueKey('check-${r['k']}'),
              children: [
                cell(t.what, strong: true),
                cell(t.result),
                cell(t.needed),
                Align(
                  alignment: Alignment.centerLeft,
                  child: _outcome(context, r['r'] as String?),
                ),
              ],
            ),
      ],
    );
  }

  Widget _outcome(BuildContext context, String? r) {
    final c = context.colors;
    final (text, background, foreground) = switch (r) {
      'pass' => ('Pass', c.okBg, c.okText),
      'staff' => ('Staff', c.cream, c.orangeText),
      'fail' => ('Fail', c.dangerSoft, c.danger),
      _ => ('Info', c.s100, c.s700),
    };
    return Tag(text, background: background, foreground: foreground, size: 10);
  }
}

/// One row of the table in plain words. Null = a check this app does not know.
({String what, String result, String needed})? checkRowText(
  Map<String, dynamic> row,
) {
  final v = row['v'];
  final need = row['need'];
  String score(Object? x) => x is num ? x.toStringAsFixed(2) : 'Not measured';
  String yes(String good, String bad, [String none = 'Not checked']) =>
      switch (v) {
        true => good,
        false => bad,
        _ => none,
      };
  final limit = need is num ? '${need.toStringAsFixed(2)} or more' : '';
  return switch (row['k']) {
    'id_face' => (
      what: 'Face on the ID photo',
      result: yes('Found', 'Not found'),
      needed: 'Found',
    ),
    'selfie_face' => (
      what: 'Face in the selfie',
      result: yes('Found', 'Not found'),
      needed: 'Found',
    ),
    'score' => (
      what: 'ID face matches selfie',
      result: score(v),
      needed: limit,
    ),
    'score_more' => (
      what: 'Same match, 2 other selfie pictures',
      result: v is List && v.isNotEmpty
          ? v.map(score).join(' and ')
          : 'Not measured',
      needed: 'No limit',
    ),
    'same' => (
      what: 'One person in all selfie pictures',
      result: score(v),
      needed: limit,
    ),
    'steps' => (
      what: 'Live steps (closer, turn head)',
      result: yes('Done', 'Not clear', 'Not clear'),
      needed: 'Done',
    ),
    'color_face' => (
      what: 'Screen color on the face',
      result: v == null ? 'Not seen' : score(v),
      needed: limit,
    ),
    'color_eyes' => (
      what: 'Screen color in the eyes',
      result: v == null ? 'Not seen' : score(v),
      needed: limit,
    ),
    'phone' => (
      what: 'Real phone, real app',
      result: switch (v) {
        'ok' => row['app'] == 'test' ? 'Yes (test build)' : 'Yes',
        'not_real' => 'Not a normal phone',
        'other_app' => 'Not our app',
        'app_unknown' => 'Real phone, app not known',
        'web' => 'Sent from the web',
        'not_set_up' => 'iPhone check not set up yet',
        'old_app' => 'Older app, not asked',
        _ => 'No answer${row['why'] is String ? ' (${row['why']})' : ''}',
      },
      needed: 'Yes, by Google or Apple',
    ),
    'sharp' => (
      what: 'ID photo is sharp',
      result: yes('Yes', 'May be blurry'),
      needed: 'Yes',
    ),
    'bright' => (
      what: 'ID photo has good light',
      result: yes('Yes', 'Too dark or bright'),
      needed: 'Yes',
    ),
    'name' => (
      what: 'Name on the ID',
      result: switch (v) {
        'match' => 'Matches',
        'partial' => 'Partly matches',
        'no' => 'Does not match',
        _ => 'Not read',
      },
      needed: 'Matches',
    ),
    'adult' => (
      what: 'Age on the ID',
      result: yes('18 or older', 'Under 18', 'Not read'),
      needed: '18 or older',
    ),
    'expired' => (
      what: 'ID expiry date',
      result: yes('Expired', 'Not expired', 'No date read'),
      needed: 'Not expired',
    ),
    'id_number' => (
      what: 'ID number',
      result: switch (v) {
        'read' => 'Read, no other account',
        'used' => 'Another account uses it',
        'banned' => 'Banned',
        _ => 'Not read',
      },
      needed: 'Read, not used before',
    ),
    'tries' => (
      what: 'Failed tries in the last 24 hours',
      result: '${v ?? 0}',
      needed: 'Less than $need',
    ),
    'sent_back' => (
      what: 'Sent back by staff before',
      result: yes('Suspicious or no reason', 'No'),
      needed: 'No',
    ),
    'number' => (
      what: 'Phone number used before',
      result: yes('Had other accounts', 'No'),
      needed: 'No',
    ),
    'ban' => (
      what: 'Ban on this person',
      result: yes('Yes', 'No'),
      needed: 'No',
    ),
    _ => null,
  };
}
