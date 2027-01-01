import 'dart:typed_data';

import 'package:flutter_test/flutter_test.dart';
import 'package:magicepaperapp/waveshare/models/waveshare_nfc_profile.dart';
import 'package:magicepaperapp/waveshare/services/waveshare_image_codec.dart';
import 'package:magicepaperapp/waveshare/services/waveshare_nfc_protocol.dart';

void main() {
  testWidgets(
      'ISO-DEP secondary transfer falls back to primary when chunk exceeds secondary length',
      (tester) async {
    final profile = WaveshareNfcProfile.fromType(7);
    final totalBytes = profile.packetCount * profile.payloadLength; // 4736
    final primary = Uint8List.fromList(
      List<int>.generate(totalBytes, (i) => (i + 1) & 0xFF),
    );
    // Longer than offset 250, shorter than offset + chunkSize (500).
    final secondary = Uint8List.fromList(List<int>.filled(300, 0xAA));

    var inSecondaryBank = false;
    final secondaryChunks = <Uint8List>[];

    final protocol = WaveshareNfcProtocol(
      transceive: (command, _) async {
        if (command.length == 6 && command[0] == 116 && command[1] == 153) {
          if (command[5] == 38) {
            inSecondaryBank = true;
          } else if (command[5] == 34) {
            // Stop before the 6s refresh wait once all secondary chunks finish.
            return Uint8List.fromList([0x63, 0x00]);
          }
        } else if (inSecondaryBank &&
            command.length > 5 &&
            command[0] == 116 &&
            command[1] == 154) {
          secondaryChunks.add(Uint8List.fromList(command.sublist(5)));
        }
        return Uint8List.fromList([0x90, 0x00]);
      },
    );

    final resultFuture = protocol.writeDisplay(
      profile,
      WaveshareImageData(primary: primary, secondary: secondary),
      isIsoDep: true,
    );
    await tester.pump(const Duration(seconds: 2));
    final result = await resultFuture;

    expect(result, isFalse);
    expect(secondaryChunks.length, greaterThanOrEqualTo(2));
    // Chunk 0 (offset 0..250) fits in secondary (length 300).
    expect(secondaryChunks[0], secondary.sublist(0, 250));
    // Chunk 1 (offset 250..500) exceeds secondary (length 300) -> falls back to primary.
    expect(secondaryChunks[1], primary.sublist(250, 500));
  });
}
