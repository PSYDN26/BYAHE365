import 'dart:math' as math;
import 'dart:typed_data';

import 'package:feature_profile/src/domain/models.dart';
import 'package:image/image.dart' as img;
import 'package:meta/meta.dart';

/// How well the name on the ID matches the account name.
enum NameMatch {
  match,
  partial,
  no;

  static NameMatch? fromWire(Object? v) {
    for (final m in values) {
      if (m.name == v) return m;
    }
    return null;
  }
}

/// Free checks on one KYC photo. HINTS for the reviewer only: a modified app
/// can fake them, so they never approve anything. Null = not checked.
@immutable
class KycHints {
  const KycHints({
    this.sharp,
    this.bright,
    this.face,
    this.name,
    this.adult,
    this.expired,
    this.idNumber,
    this.live,
    this.engine = 'basic',
  });

  factory KycHints.fromJson(Map<String, dynamic> j) => KycHints(
    sharp: j['sharp'] as bool?,
    bright: j['bright'] as bool?,
    face: j['face'] as bool?,
    name: NameMatch.fromWire(j['name']),
    adult: j['adult'] as bool?,
    expired: j['expired'] as bool?,
    live: (j['live'] as Map<String, dynamic>?)?.map(
      (k, v) => MapEntry(k, v == true),
    ),
    engine: j['engine'] as String? ?? 'basic',
  );

  final bool? sharp;
  final bool? bright;
  final bool? face;
  final NameMatch? name;
  final bool? adult;
  final bool? expired;

  /// Read from the ID. Sent once for the duplicate check (the server keeps
  /// only a keyed hash and the last 4), never stored in the hints.
  final String? idNumber;

  /// The steps of the live selfie: oval, closer, turn, colors. Null for
  /// other papers and for a selfie from the plain camera.
  final Map<String, bool>? live;

  /// `mlkit` (text + face read on the phone) or `basic` (photo only).
  final String engine;

  /// What the server stores: no ID number, no ID text.
  Map<String, Object?> toJson() => {
    'v': 1,
    'engine': engine,
    'sharp': ?sharp,
    'bright': ?bright,
    'face': ?face,
    'name': ?name?.name,
    'adult': ?adult,
    'expired': ?expired,
    'live': ?live,
  };

  KycHints merge(KycHints other) => KycHints(
    sharp: other.sharp ?? sharp,
    bright: other.bright ?? bright,
    face: other.face ?? face,
    name: other.name ?? name,
    adult: other.adult ?? adult,
    expired: other.expired ?? expired,
    idNumber: other.idNumber ?? idNumber,
    live: other.live ?? live,
    engine: other.engine == 'mlkit' ? 'mlkit' : engine,
  );

  /// Adds what a second reading of the SAME photo found. A clear answer of the
  /// first reading stays; the better name match wins.
  KycHints fillFrom(KycHints again) => again
      .merge(this)
      .merge(
        KycHints(
          name: (again.name?.index ?? 9) < (name?.index ?? 9)
              ? again.name
              : name,
          engine: engine,
        ),
      );
}

/// Which documents get which checks.
extension KycDocChecks on KycDocType {
  /// IDs with a face, a name, a birthday, an expiry and a number.
  bool get isPhotoId =>
      this == KycDocType.governmentId || this == KycDocType.driversLicense;

  bool get wantsFace => isPhotoId || this == KycDocType.selfie;

  bool get wantsText => isPhotoId || this == KycDocType.nbiClearance;
}

/// The photo turned to the right, `quarters` x 90 degrees, as JPEG.
Uint8List turnPhoto(({Uint8List bytes, int quarters}) p) => img.encodeJpg(
  img.copyRotate(img.decodeImage(p.bytes)!, angle: 90 * p.quarters),
  quality: 92,
);

/// Sharpness and light from the picture itself (works on web too).
///
/// Sharpness = variance of the Laplacian on a 480 px grey copy; under
/// [blurLimit] the photo is likely blurred. Light = mean grey 45..225.
KycHints photoQuality(Uint8List bytes, {double blurLimit = 60}) {
  final decoded = img.decodeImage(bytes);
  if (decoded == null) return const KycHints();
  final small = decoded.width > 480
      ? img.copyResize(decoded, width: 480)
      : decoded;
  final w = small.width;
  final h = small.height;
  final grey = Float64List(w * h);
  var sum = 0.0;
  for (var y = 0; y < h; y++) {
    for (var x = 0; x < w; x++) {
      final p = small.getPixel(x, y);
      final g = 0.299 * p.r + 0.587 * p.g + 0.114 * p.b;
      grey[y * w + x] = g;
      sum += g;
    }
  }
  final mean = sum / (w * h);
  var lapSum = 0.0;
  var lapSq = 0.0;
  var n = 0;
  for (var y = 1; y < h - 1; y++) {
    for (var x = 1; x < w - 1; x++) {
      final i = y * w + x;
      final l =
          grey[i - 1] + grey[i + 1] + grey[i - w] + grey[i + w] - 4 * grey[i];
      lapSum += l;
      lapSq += l * l;
      n++;
    }
  }
  final variance = n == 0 ? 0.0 : lapSq / n - math.pow(lapSum / n, 2);
  return KycHints(
    sharp: variance >= blurLimit,
    bright: mean > 45 && mean < 225,
  );
}

const _months = {
  'JAN': 1, 'FEB': 2, 'MAR': 3, 'APR': 4, 'MAY': 5, 'JUN': 6, //
  'JUL': 7, 'AUG': 8, 'SEP': 9, 'OCT': 10, 'NOV': 11, 'DEC': 12,
};

/// Dates found in one line of ID text (YYYY-MM-DD, MM/DD/YYYY, DD MON YYYY,
/// MON DD, YYYY).
List<DateTime> datesIn(String line) {
  final s = line.toUpperCase();
  final out = <DateTime>[];
  void add(int y, int m, int d) {
    if (y < 1900 || y > 2100 || m < 1 || m > 12 || d < 1 || d > 31) return;
    final dt = DateTime(y, m, d);
    if (dt.month == m) out.add(dt);
  }

  for (final x in RegExp(
    r'\b(\d{4})[-/. ](\d{1,2})[-/. ](\d{1,2})\b',
  ).allMatches(s)) {
    add(int.parse(x[1]!), int.parse(x[2]!), int.parse(x[3]!));
  }
  for (final x in RegExp(
    r'\b(\d{1,2})[-/. ](\d{1,2})[-/. ](\d{4})\b',
  ).allMatches(s)) {
    // Philippine IDs write month first (MM/DD/YYYY).
    add(int.parse(x[3]!), int.parse(x[1]!), int.parse(x[2]!));
  }
  for (final x in RegExp(
    r'\b(\d{1,2})[ -]?([A-Z]{3})[A-Z]*[ ,.-]*(\d{4})\b',
  ).allMatches(s)) {
    final m = _months[x[2]];
    if (m != null) add(int.parse(x[3]!), m, int.parse(x[1]!));
  }
  for (final x in RegExp(
    r'\b([A-Z]{3})[A-Z]*[ .]*(\d{1,2})[ ,.]+(\d{4})\b',
  ).allMatches(s)) {
    final m = _months[x[1]];
    if (m != null) add(int.parse(x[3]!), m, int.parse(x[2]!));
  }
  return out;
}

String _plain(String s) =>
    s.toUpperCase().replaceAll('Ñ', 'N').replaceAll(RegExp('[^A-Z0-9 ]'), ' ');

/// ID number shapes seen on Philippine IDs, most specific first. In a shape,
/// A = letter, 9 = digit, - = a dash, a dot, a space or nothing.
const _idShapes = [
  '9999-9999-9999-9999', // National ID (PCN)
  'A99-99-999999', // LTO driver's license
  '9999-9999999-9', // UMID (CRN)
  '99-999999999-9', // PhilHealth
  '99-9999999-9', // SSS
  '999-999-999-99999', // TIN with a long branch code
  '999-999-999-999', // TIN with a branch code
  '999-999-999', // TIN
  'A9999999A', // passport
  'AA9999999', // old passport
  'A9999999',
];

RegExp _shapeToRegExp(String shape) {
  final body = shape
      .split('')
      .map(
        (c) => switch (c) {
          'A' => '[A-Z]',
          '9' => _digit,
          _ => '[-. ]{0,3}',
        },
      )
      .join();
  return RegExp('(?<![A-Z0-9])$body(?![A-Z0-9])');
}

/// A digit, or a letter that a text reader often gives for one.
const _digit = '[0-9OQILSBZ]';
const _lookalikes = {
  'O': '0', 'Q': '0', 'I': '1', 'L': '1', 'S': '5', 'B': '8', 'Z': '2', //
};

/// Words that stand before or above the number.
final _numberLabel = RegExp(
  r'\b(?:PCN|PSN|CRN|TIN|SSS|MID|PRN|PIN|VIN)\b'
  r'|\b(?:ID|LICEN[SC]E|PASSPORT|PASAPORTE|CARD|REGISTRATION|REG|CONTROL|REFERENCE|REF|MEMBERSHIP)'
  r'\W{0,3}(?:NO|NUMBER|NUM|BLG)\b',
);

/// The ID number in the text of an ID, only letters and digits; null when
/// none is found. The server compares it with the numbers of other accounts,
/// so a reading slip (O for 0) must give the same number each time.
String? idNumberIn(String text) {
  final lines = [
    for (final l in text.toUpperCase().split('\n'))
      // Long dashes, and no dates or +63 numbers.
      l
          .replaceAll(RegExp('[\u2010-\u2015\u2212_~]'), '-')
          .replaceAll(RegExp(r'\+\s?63[-\d ]+'), '#')
          .replaceAll(
            RegExp(
              r'\b(?:\d{4}[-/. ]\d{1,2}[-/. ]\d{1,2}|\d{1,2}[-/. ]\d{1,2}[-/. ]\d{4})\b(?![-. ]?\d)',
            ),
            '#',
          ),
  ];
  for (final shape in _idShapes) {
    final p = _shapeToRegExp(shape);
    for (final l in lines) {
      for (final m in p.allMatches(l)) {
        final n = _asShape(m[0]!, shape.replaceAll('-', ''));
        if (n != null) return n;
      }
    }
  }
  // Other IDs: what stands next to or under the words "ID No.".
  for (var i = 0; i < lines.length; i++) {
    final label = _numberLabel.firstMatch(lines[i]);
    if (label == null) continue;
    for (final l in [
      lines[i].substring(label.end),
      if (i + 1 < lines.length) lines[i + 1],
    ]) {
      final m = RegExp('[A-Z0-9][A-Z0-9-]{4,}[A-Z0-9]').firstMatch(l);
      final n = m == null ? null : m[0]!.replaceAll('-', '');
      if (n != null && n.length <= 20 && RegExp('[0-9]{4}').hasMatch(n)) {
        return n;
      }
    }
  }
  return null;
}

/// [found] without dashes, with letters in the place of a digit corrected.
/// Null when too many were letters, so it is a word and not a number.
String? _asShape(String found, String shape) {
  final s = found.replaceAll(RegExp('[^A-Z0-9]'), '');
  final out = StringBuffer();
  var fixed = 0;
  for (var i = 0; i < s.length; i++) {
    final digit = shape[i] == '9' ? _lookalikes[s[i]] : null;
    if (digit != null) fixed++;
    out.write(digit ?? s[i]);
  }
  return fixed > 3 ? null : out.toString();
}

/// Name, age, expiry and ID number from the text read off an ID.
KycHints readIdText(
  String text, {
  required String? accountName,
  required DateTime today,
  bool wantIdNumber = true,
}) {
  final lines = text.toUpperCase().split('\n');
  final words = _plain(text).split(RegExp(r'\s+')).toSet();

  NameMatch? name;
  final parts = _plain(
    accountName ?? '',
  ).split(RegExp(r'\s+')).where((w) => w.length >= 2).toSet();
  if (parts.isNotEmpty) {
    final found = parts.where(words.contains).length;
    name = found == parts.length
        ? NameMatch.match
        : found > 0
        ? NameMatch.partial
        : NameMatch.no;
  }

  DateTime? birth;
  DateTime? expiry;
  final all = <DateTime>[];
  for (var i = 0; i < lines.length; i++) {
    final here = datesIn(lines[i]);
    final next = i + 1 < lines.length ? datesIn(lines[i + 1]) : <DateTime>[];
    all.addAll(here);
    final l = lines[i];
    if (birth == null && RegExp(r'BIRTH|\bDOB\b|KAPANGANAKAN').hasMatch(l)) {
      birth = here.firstOrNull ?? next.firstOrNull;
    }
    if (expiry == null &&
        RegExp('EXPIR|VALID UNTIL|VALID THRU|VALIDITY').hasMatch(l)) {
      expiry = here.lastOrNull ?? next.firstOrNull;
    }
  }
  // No labels: the oldest date at least 15 years ago is the birthday.
  if (birth == null) {
    final old = all.where((d) => d.isBefore(DateTime(today.year - 15)));
    if (old.isNotEmpty) birth = old.reduce((a, b) => a.isBefore(b) ? a : b);
  }
  bool? adult;
  if (birth != null) {
    final eighteen = DateTime(birth.year + 18, birth.month, birth.day);
    adult = !eighteen.isAfter(today);
  }
  final expired = expiry?.isBefore(today);

  return KycHints(
    name: name,
    adult: adult,
    expired: expired,
    idNumber: wantIdNumber ? idNumberIn(text) : null,
    engine: 'mlkit',
  );
}
