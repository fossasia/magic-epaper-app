import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:magicepaperapp/ndef_screen/models/v_card_data.dart';
import 'package:magicepaperapp/ndef_screen/services/ndef_record_parser.dart';
import 'package:ndef/ndef.dart' as ndef;

void main() {
  VCardData card(String firstName, String lastName) => VCardData(
        firstName: firstName,
        lastName: lastName,
        organization: '',
        title: '',
        mobileNumber: '',
        emailAddress: '',
        street: '',
        city: '',
        zipCode: '',
        country: '',
        website: '',
      );

  group('vCard NDEF record', () {
    test('payload is UTF-8 encoded', () {
      final record = NDEFRecordFactory.createVCardRecord(card('Zoë', 'Dvořák'));
      final text = utf8.decode(record.payload!, allowMalformed: true);

      expect(text, contains('FN;CHARSET=UTF-8:Zoë Dvořák'));
      expect(text, contains('N;CHARSET=UTF-8:Dvořák;Zoë;;;'));
    });

    test('name of a UTF-8 vCard read from a tag is decoded', () {
      final record = ndef.MimeRecord(
        decodedType: 'text/vcard',
        payload: utf8.encode(
          'BEGIN:VCARD\nVERSION:3.0\nFN;CHARSET=UTF-8:Zoë Dvořák\nEND:VCARD\n',
        ),
      );

      expect(NDEFRecordParser.getRecordInfo(record), 'vCard: Zoë Dvořák');
    });

    test('name of a vCard written one byte per character is still read', () {
      final record = ndef.MimeRecord(
        decodedType: 'text/vcard',
        payload: latin1.encode(
          'BEGIN:VCARD\nVERSION:3.0\nFN;CHARSET=UTF-8:José Silva\nEND:VCARD\n',
        ),
      );

      expect(NDEFRecordParser.getRecordInfo(record), 'vCard: José Silva');
    });
  });
}
