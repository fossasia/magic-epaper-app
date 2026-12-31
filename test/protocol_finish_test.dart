import 'dart:convert';
import 'dart:ui';

import 'package:flutter/services.dart';
import 'package:flutter_nfc_kit/flutter_nfc_kit.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:get_it/get_it.dart';
import 'package:image/image.dart' as img;
import 'package:magicepaperapp/l10n/app_localizations.dart';
import 'package:magicepaperapp/utils/epd/epd.dart';
import 'package:magicepaperapp/utils/protocol.dart';

class _FakeEpd extends Fake implements Epd {}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const nfcChannel = MethodChannel('flutter_nfc_kit/method');
  const toastChannel = MethodChannel('PonnamKarthik/fluttertoast');

  late List<String> nfcCalls;
  late NFCTag polledTag;
  late bool failTransceive;
  late bool failFinish;

  setUp(() async {
    nfcCalls = <String>[];
    failTransceive = false;
    failFinish = false;
    polledTag = NFCTag(
      NFCTagType.mifare_classic,
      '01020304',
      'ISO 14443-3A',
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
    );

    final l10n = await AppLocalizations.delegate.load(const Locale('en'));
    GetIt.instance.registerSingleton<AppLocalizations>(l10n);

    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(toastChannel, (_) async => true);
    messenger.setMockMethodCallHandler(nfcChannel, (call) async {
      nfcCalls.add(call.method);
      switch (call.method) {
        case 'getNFCAvailability':
          return 'available';
        case 'poll':
          return jsonEncode(polledTag.toJson());
        case 'transceive':
          if (failTransceive) {
            throw PlatformException(code: 'IO_ERROR', message: 'tag lost');
          }
          return Uint8List(2);
        case 'finish':
          if (failFinish) {
            throw PlatformException(code: 'FINISH_ERROR', message: 'stale tag');
          }
          return null;
        default:
          return null;
      }
    });
  });

  tearDown(() async {
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(nfcChannel, null);
    messenger.setMockMethodCallHandler(toastChannel, null);
    await GetIt.instance.reset();
  });

  test('finishes the NFC session when a non-ISO15693 tag is scanned', () async {
    final protocol = Protocol(epd: _FakeEpd());
    final image = img.Image(width: 8, height: 8);

    await expectLater(
      protocol.writeImages(image),
      throwsA(GetIt.instance<AppLocalizations>().notMagicEpaperHardware),
    );

    expect(nfcCalls, contains('poll'));
    expect(nfcCalls, contains('finish'));
  });

  test('finishes the NFC session when transceive fails mid-transfer', () async {
    failTransceive = true;
    polledTag = NFCTag(
      NFCTagType.iso15693,
      '0102030405060708',
      'ISO 15693',
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
    );
    final protocol = Protocol(epd: _FakeEpd());
    final image = img.Image(width: 8, height: 8);

    await expectLater(
      protocol.writeImages(image),
      throwsA(isA<PlatformException>()),
    );

    expect(nfcCalls, contains('poll'));
    expect(nfcCalls, contains('finish'));
  });

  test('preserves transfer error when finish also throws', () async {
    failTransceive = true;
    failFinish = true;
    polledTag = NFCTag(
      NFCTagType.iso15693,
      '0102030405060708',
      'ISO 15693',
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
      null,
    );
    final protocol = Protocol(epd: _FakeEpd());
    final image = img.Image(width: 8, height: 8);

    await expectLater(
      protocol.writeImages(image),
      throwsA(
          isA<PlatformException>().having((e) => e.code, 'code', 'IO_ERROR')),
    );

    expect(nfcCalls, contains('poll'));
    expect(nfcCalls, contains('finish'));
  });
}
