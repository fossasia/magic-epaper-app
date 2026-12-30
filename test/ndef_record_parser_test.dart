import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:magicepaperapp/ndef_screen/services/ndef_record_parser.dart';
import 'package:ndef/ndef.dart' as ndef;

void main() {
  test('extracts name from N: line when FN: is missing', () {
    const vCard =
        'BEGIN:VCARD\nVERSION:2.1\nNOTE:Team;Call\nN:Verma;Asha;;;\nEND:VCARD';

    final record = ndef.MimeRecord(
      decodedType: 'text/vcard',
      payload: Uint8List.fromList(vCard.codeUnits),
    );

    expect(
      NDEFRecordParser.getRecordInfo(record),
      'vCard: Asha Verma',
    );
  });

  test('extracts name from grouped N: and FN: lines', () {
    const vCard = 'BEGIN:VCARD\nVERSION:3.0\nitem1.N:Verma;Asha;;;\nEND:VCARD';

    final record = ndef.MimeRecord(
      decodedType: 'text/vcard',
      payload: Uint8List.fromList(vCard.codeUnits),
    );

    expect(
      NDEFRecordParser.getRecordInfo(record),
      'vCard: Asha Verma',
    );
  });
}
