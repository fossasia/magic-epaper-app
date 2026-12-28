import 'package:flutter_test/flutter_test.dart';
import 'package:magicepaperapp/image_library/utils/epd_utils.dart';
import 'package:magicepaperapp/utils/epd/goodisplay_2color.dart';
import 'package:magicepaperapp/utils/epd/oepl_ble_displays.dart';
import 'package:magicepaperapp/utils/epd/supported_displays.dart';

void main() {
  test('every offered display is found again from a saved image', () {
    for (final display in supportedDisplays()) {
      final found = EpdUtils.getEpdFromMetadata({
        'epdModel': display.modelId,
        'epdWidth': display.width,
        'epdHeight': display.height,
        'epdColors': [for (final c in display.colors) c.toARGB32()],
      });
      expect(found.modelId, display.modelId, reason: display.modelId);
      expect((found.width, found.height), (display.width, display.height),
          reason: display.modelId);
    }
  });

  test('a BLE display image is not sent as a generic NFC display', () {
    final found = EpdUtils.getEpdFromMetadata({
      'epdModel': OeplBle29Bwry().modelId,
      'epdWidth': 296,
      'epdHeight': 128,
      'epdColors': [for (final c in OeplBle29Bwry().colors) c.toARGB32()],
    });
    expect(found, isA<OeplBleDisplay>());
  });

  test('a bulk badge saved with only the model keeps its display', () {
    final found = EpdUtils.getEpdFromMetadata({'epdModel': 'GDEY0213B74'});
    expect(found, isA<GDEY0213B74>());
  });
}
