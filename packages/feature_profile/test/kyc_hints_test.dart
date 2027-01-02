import 'dart:typed_data';

import 'package:byahe_ui/byahe_ui.dart';
import 'package:feature_profile/feature_profile.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';

// Made-up ID text only (the repo is public): no real person's details.
const _license = '''
REPUBLIC OF THE PHILIPPINES
LAND TRANSPORTATION OFFICE
DRIVER'S LICENSE
DELA CRUZ, JUAN SANTOS
Date of Birth 1990/01/31
License No. N01-23-456789
Expiration Date 2030/01/31
''';

Uint8List _png(img.Image i) => Uint8List.fromList(img.encodePng(i));

void main() {
  final today = DateTime(2026, 12, 22);

  test('reads name, age, expiry and license number', () {
    final h = readIdText(_license, accountName: 'Juan Dela Cruz', today: today);
    expect(h.name, NameMatch.match);
    expect(h.adult, isTrue);
    expect(h.expired, isFalse);
    expect(h.idNumber, 'N0123456789');
    expect(h.engine, 'mlkit');
  });

  test('partial and wrong names, minors and expired IDs', () {
    expect(
      readIdText(_license, accountName: 'Juan Reyes', today: today).name,
      NameMatch.partial,
    );
    expect(
      readIdText(_license, accountName: 'Maria Santos', today: today).name,
      NameMatch.partial,
    );
    expect(
      readIdText(_license, accountName: 'Pedro Penduko', today: today).name,
      NameMatch.no,
    );
    const minor = 'BIRTH 12/01/2010\nVALID UNTIL 01/15/2025';
    final h = readIdText(minor, accountName: null, today: today);
    expect(h.adult, isFalse);
    expect(h.expired, isTrue);
    expect(h.name, isNull);
  });

  test('date formats used on Philippine IDs', () {
    expect(datesIn('1990-01-31'), [DateTime(1990, 1, 31)]);
    expect(datesIn('01/31/1990'), [DateTime(1990, 1, 31)]);
    expect(datesIn('31 JAN 1990'), [DateTime(1990, 1, 31)]);
    expect(datesIn('JANUARY 31, 1990'), [DateTime(1990, 1, 31)]);
    expect(datesIn('JANUARY 31,1990'), [DateTime(1990, 1, 31)]);
    expect(datesIn('JAN31, 1990'), [DateTime(1990, 1, 31)]);
    expect(datesIn('1990/02/30'), isEmpty);
  });

  test('ID number patterns', () {
    String? n(String t) =>
        readIdText(t, accountName: null, today: today).idNumber;
    expect(n('PCN 1234-5678-9012-3456'), '1234567890123456');
    expect(n('CRN 0111-1234567-8'), '011112345678');
    expect(n('PASSPORT NO P1234567A'), 'P1234567A');
    expect(n('NO NUMBER HERE'), isNull);
    // What a text reader really gives: spaces, long dashes, O for 0, no dash.
    expect(n('1234 5678 9012 3456'), '1234567890123456');
    expect(n('1234 – 5678 – 9012 – 3456'), '1234567890123456');
    expect(n('LICENSE NO.\nNO1-23-4S6789'), 'N0123456789');
    expect(n('N0123456789'), 'N0123456789');
    expect(n('TIN 123-456-789-00000'), '12345678900000');
    expect(n('PHILHEALTH\n12-345678901-2'), '123456789012');
    // Other IDs: next to or under the label.
    expect(n('REGISTRATION NO. 0123456'), '0123456');
    expect(n('PRN\n100012AB34567 P'), '100012AB34567');
    // Dates, phone numbers and words are not ID numbers.
    expect(n('DATE OF BIRTH 1990-01-31\n2030/01/31'), isNull);
    expect(n('IN CASE OF EMERGENCY\n0917 123 4567\n+63 917 123 4567'), isNull);
    expect(n('ID NO.\nJUAN SANTOS'), isNull);
    expect(n('SOLIBOLLO BISSOZ'), isNull);
    expect(
      readIdText(
        _license,
        accountName: null,
        today: today,
        wantIdNumber: false,
      ).idNumber,
      isNull,
    );
  });

  test('an ID that lies on its side is read after a turn', () async {
    final photo = _png(img.Image(width: 40, height: 20));
    final widths = <int>[];
    final h = await analyzeKycPhoto(
      KycDocType.governmentId,
      photo,
      accountName: 'Juan Dela Cruz',
      today: today,
      scan: (bytes, {required text, required face}) async {
        widths.add(img.decodeImage(bytes)!.width);
        // The first reading gets a part of the name, the third one all.
        return (
          text: switch (widths.length) {
            1 => 'JUAN',
            3 => _license,
            _ => '#',
          },
          face: true,
        );
      },
    );
    expect(widths, [40, 20, 40], reason: 'stops when the number is there');
    expect(h.idNumber, 'N0123456789');
    expect(h.name, NameMatch.match);
    expect(h.adult, isTrue);
    expect(h.face, isTrue);
  });

  test('stored hints never carry the ID number', () {
    final h = readIdText(_license, accountName: 'Juan Dela Cruz', today: today);
    expect(h.toJson().toString(), isNot(contains('456789')));
    expect(KycHints.fromJson(h.toJson()).name, NameMatch.match);
  });

  test('photo quality: sharp vs flat, dark vs normal', () {
    final checker = img.Image(width: 200, height: 200);
    for (var y = 0; y < 200; y++) {
      for (var x = 0; x < 200; x++) {
        final on = ((x ~/ 4) + (y ~/ 4)).isEven;
        checker.setPixelRgb(x, y, on ? 230 : 30, on ? 230 : 30, on ? 230 : 30);
      }
    }
    final flat = img.Image(width: 200, height: 200)
      ..clear(img.ColorRgb8(128, 128, 128));
    final dark = img.Image(width: 200, height: 200)
      ..clear(img.ColorRgb8(10, 10, 10));
    expect(photoQuality(_png(checker)).sharp, isTrue);
    expect(photoQuality(_png(flat)).sharp, isFalse);
    expect(photoQuality(_png(flat)).bright, isTrue);
    expect(photoQuality(_png(dark)).bright, isFalse);
    expect(photoQuality(Uint8List.fromList([1, 2, 3])).sharp, isNull);
  });

  testWidgets('reviewer sees hints, duplicates and can check a number', (
    tester,
  ) async {
    String? asked;
    await tester.pumpWidget(
      MaterialApp(
        theme: buildByaheTheme(),
        home: Scaffold(
          body: KycHintsView(
            checks: const {
              'sharp': false,
              'face': true,
              'name': 'no',
              'id_last4': '6789',
              'id_source': 'phone',
              'duplicates': <String>[],
            },
            onCheckNumber: (n) async {
              asked = n;
              return {
                'id_last4': '567A',
                'id_source': 'staff',
                'duplicates': ['BYAHE-TEST23'],
              };
            },
          ),
        ),
      ),
    );
    expect(find.text('May be blurry'), findsOneWidget);
    expect(find.text('Face found'), findsOneWidget);
    expect(find.text('Name does not match'), findsOneWidget);
    expect(find.text('ID no. ends 6789 (read by phone)'), findsOneWidget);
    expect(find.byKey(const Key('kyc-duplicate')), findsNothing);

    await tester.enterText(find.byKey(const Key('kyc-id-number')), 'P1234567A');
    await tester.tap(find.byKey(const Key('kyc-check-number')));
    await tester.pumpAndSettle();
    expect(asked, 'P1234567A');
    expect(find.text('Same ID number as BYAHE-TEST23'), findsOneWidget);
    expect(find.text('ID no. ends 567A (typed by staff)'), findsOneWidget);
  });

  testWidgets('no checks: says so, and no number box for other papers', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: buildByaheTheme(),
        home: const Scaffold(body: KycHintsView(checks: null)),
      ),
    );
    expect(find.text('No automatic checks for this photo.'), findsOneWidget);
    expect(find.byKey(const Key('kyc-id-number')), findsNothing);
  });
}
