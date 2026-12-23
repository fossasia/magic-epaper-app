import 'package:flutter_test/flutter_test.dart';
import 'package:magicepaperapp/ndef_screen/models/v_card_data.dart';

VCardData _card({
  String lastName = 'Lovelace',
  String organization = 'Analytical Engines',
  String street = 'Main Road',
}) {
  return VCardData(
    firstName: 'Ada',
    lastName: lastName,
    organization: organization,
    title: 'Engineer',
    mobileNumber: '+1 555 0100',
    emailAddress: 'ada@example.com',
    street: street,
    city: 'Kanpur',
    zipCode: '208016',
    country: 'India',
    website: 'https://example.com',
  );
}

void main() {
  group('VCardData', () {
    test('commas and semicolons in text fields are escaped', () {
      final vcard = _card(
        organization: 'Doe, Inc; Ltd',
        street: '12, MG Road; Block A',
      ).toVCardString();

      expect(vcard, contains(r'ORG;CHARSET=UTF-8:Doe\, Inc\; Ltd'));
      expect(
        vcard,
        contains(r'ADR;CHARSET=UTF-8;TYPE=HOME:;;12\, MG Road\; Block A;'
            'Kanpur;;208016;India'),
      );
    });

    test('a semicolon in a name keeps the N fields in place', () {
      final vcard = _card(lastName: 'Smith;Jones').toVCardString();

      expect(vcard, contains(r'N;CHARSET=UTF-8:Smith\;Jones;Ada;;;'));
    });

    test('REV is the current UTC time', () {
      final before =
          DateTime.now().toUtc().subtract(const Duration(seconds: 1));
      final vcard = _card().toVCardString();
      final after = DateTime.now().toUtc().add(const Duration(seconds: 1));

      final match =
          RegExp(r'^REV:(\d{8}T\d{6}Z)$', multiLine: true).firstMatch(vcard);
      expect(match, isNotNull);
      final rev = DateTime.parse(match!.group(1)!);
      expect(rev.isBefore(before), isFalse);
      expect(rev.isAfter(after), isFalse);
    });
  });
}
