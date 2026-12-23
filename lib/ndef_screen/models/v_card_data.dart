class VCardData {
  final String firstName;
  final String lastName;
  final String organization;
  final String title;
  final String mobileNumber;
  final String emailAddress;
  final String street;
  final String city;
  final String zipCode;
  final String country;
  final String website;

  VCardData({
    required this.firstName,
    required this.lastName,
    required this.organization,
    required this.title,
    required this.mobileNumber,
    required this.emailAddress,
    required this.street,
    required this.city,
    required this.zipCode,
    required this.country,
    required this.website,
  });

  String toVCardString() {
    StringBuffer vcard = StringBuffer();

    vcard.writeln('BEGIN:VCARD');
    vcard.writeln('VERSION:3.0');

    if (firstName.isNotEmpty || lastName.isNotEmpty) {
      vcard.writeln(
          'FN;CHARSET=UTF-8:${_escape(firstName)} ${_escape(lastName)}');
    }

    if (firstName.isNotEmpty || lastName.isNotEmpty) {
      vcard.writeln(
          'N;CHARSET=UTF-8:${_escape(lastName)};${_escape(firstName)};;;');
    }

    if (emailAddress.isNotEmpty) {
      vcard.writeln(
          'EMAIL;CHARSET=UTF-8;type=HOME,INTERNET:${_escape(emailAddress)}');
    }

    if (mobileNumber.isNotEmpty) {
      vcard.writeln('TEL;TYPE=CELL:$mobileNumber');
    }

    if (street.isNotEmpty ||
        city.isNotEmpty ||
        zipCode.isNotEmpty ||
        country.isNotEmpty) {
      vcard.writeln('ADR;CHARSET=UTF-8;TYPE=HOME:;;${_escape(street)};'
          '${_escape(city)};;${_escape(zipCode)};${_escape(country)}');
    }

    if (title.isNotEmpty) {
      vcard.writeln('TITLE;CHARSET=UTF-8:${_escape(title)}');
    }

    if (organization.isNotEmpty) {
      vcard.writeln('ORG;CHARSET=UTF-8:${_escape(organization)}');
    }

    if (website.isNotEmpty) {
      vcard.writeln('URL;CHARSET=UTF-8:$website');
    }

    String timestamp = DateTime.now()
        .toUtc()
        .toIso8601String()
        .substring(0, 19)
        .replaceAll(':', '')
        .replaceAll('-', '');
    vcard.writeln('REV:${timestamp}Z');

    vcard.writeln('END:VCARD');

    return vcard.toString();
  }

  static String _escape(String value) => value
      .replaceAll('\\', '\\\\')
      .replaceAll('\n', '\\n')
      .replaceAll(',', '\\,')
      .replaceAll(';', '\\;');
}
