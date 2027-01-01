import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:magicepaperapp/ndef_screen/services/ndef_record_parser.dart';
import 'package:ndef/ndef.dart' as ndef;

void main() {
  ndef.MimeRecord vCardRecord(String vCard) {
    return ndef.MimeRecord(
      decodedType: 'text/vcard',
      payload: Uint8List.fromList(vCard.codeUnits),
    );
  }

  test('extracts name from N: line when FN: is missing', () {
    const vCard =
        'BEGIN:VCARD\nVERSION:2.1\nNOTE:Team;Call\nN:Verma;Asha;;;\nEND:VCARD';

    expect(
      NDEFRecordParser.getRecordInfo(vCardRecord(vCard)),
      'vCard: Asha Verma',
    );
  });

  test('extracts name from N:Verma;Asha', () {
    const vCard = 'BEGIN:VCARD\nVERSION:3.0\nN:Verma;Asha\nEND:VCARD';

    expect(
      NDEFRecordParser.getRecordInfo(vCardRecord(vCard)),
      'vCard: Asha Verma',
    );
  });

  test('extracts name from an unfolded vCard continuation line', () {
    const vCard =
        'BEGIN:VCARD\r\nVERSION:3.0\r\nN:Verma;\r\n Asha;;;\r\nEND:VCARD';

    expect(
      NDEFRecordParser.getRecordInfo(vCardRecord(vCard)),
      'vCard: Asha Verma',
    );
  });

  test('extracts name from an LF-folded vCard continuation line', () {
    const vCard =
        'BEGIN:VCARD\nVERSION:3.0\nN:Verma;\n Asha;;;\nEND:VCARD';

    expect(
      NDEFRecordParser.getRecordInfo(vCardRecord(vCard)),
      'vCard: Asha Verma',
    );
  });

  test('extracts name from N: when followed by ORG:', () {
    const vCard =
        'BEGIN:VCARD\nVERSION:3.0\nN:Verma\nORG:Acme;Sales\nEND:VCARD';

    expect(
      NDEFRecordParser.getRecordInfo(vCardRecord(vCard)),
      'vCard: Verma',
    );
  });

  test('extracts name from grouped N: property', () {
    const vCard = 'BEGIN:VCARD\nVERSION:3.0\nitem1.N:Verma;Asha;;;\nEND:VCARD';

    expect(
      NDEFRecordParser.getRecordInfo(vCardRecord(vCard)),
      'vCard: Asha Verma',
    );
  });

  test('returns Contact for an empty N: property', () {
    const vCard = 'BEGIN:VCARD\nVERSION:3.0\nN:;;;;\nEND:VCARD';

    expect(
      NDEFRecordParser.getRecordInfo(vCardRecord(vCard)),
      'vCard: Contact',
    );
  });

  test('extracts name from grouped FN: property', () {
    const vCard = 'BEGIN:VCARD\nVERSION:3.0\nitem1.FN:Asha Verma\nEND:VCARD';

    expect(
      NDEFRecordParser.getRecordInfo(vCardRecord(vCard)),
      'vCard: Asha Verma',
    );
  });
  test('falls back to N when FN contains only spaces', () {
    const vCard =
        'BEGIN:VCARD\\nVERSION:3.0\\nFN:   \\nN:Verma;Asha\\nEND:VCARD';

    expect(
      NDEFRecordParser.getRecordInfo(vCardRecord(vCard)),
      'vCard: Asha Verma',
    );
  });

  test('returns Contact when FN and N contain only whitespace', () {
    const vCard =
        'BEGIN:VCARD\\nVERSION:3.0\\nFN:   \\nN: ; ; ; \\nEND:VCARD';

    expect(
      NDEFRecordParser.getRecordInfo(vCardRecord(vCard)),
      'vCard: Contact',
    );
  });

}
