import 'package:magicepaperapp/utils/epd/display_device.dart';
import 'package:magicepaperapp/utils/epd/gdeq031t10.dart';
import 'package:magicepaperapp/utils/epd/gdey037z03.dart';
import 'package:magicepaperapp/utils/epd/gdey037z03bw.dart';
import 'package:magicepaperapp/utils/epd/goodisplay_2color.dart';
import 'package:magicepaperapp/utils/epd/goodisplay_3color.dart';
import 'package:magicepaperapp/utils/epd/goodisplay_4color.dart';
import 'package:magicepaperapp/utils/epd/oepl_ble_displays.dart';
import 'package:magicepaperapp/utils/epd/santek_displays.dart';
import 'package:magicepaperapp/utils/epd/waveshare_displays.dart';
import 'package:magicepaperapp/vidabay/vidabay_display.dart';

/// Every display the app offers, in the order of the display selection screen.
List<DisplayDevice> supportedDisplays() => [
      OeplBle29Bwry(),
      OeplBle29Bwr(),
      OeplBle29Bw(),
      OeplBle35Bwry(),
      OeplBle213Bwry(),
      OeplBle213Bwr(),
      OeplBle213Bw(),
      GDEY0154D67(),
      GDEY0213B74(),
      GDEY029T94(),
      GDEY042T81(),
      GDEW0154T8D(),
      GDEW0213T5D(),
      GDEW029T5D(),
      GDEW042T2(),
      GDEY037T03(),
      GDEY0154Z90(),
      GDEY0213Z98(),
      GDEY029Z95(),
      GDEY042Z98(),
      GDEW0213Z16(),
      GDEW029Z13(),
      GDEQ042Z21(),
      GDEY037Z03(),
      GDEY029F51(),
      GDEY029F51H(),
      GDEY0213F52(),
      GDEY0266F51(),
      GDEY0266F51H(),
      GDEM0097F51(),
      GDEM0154F51H(),
      GDEM037F52(),
      GDEM042F52(),
      VidabaySnap(),
      GDEQ031T10(),
      Gdey037z03BW(),
      Gdey037z03(),
      Waveshare1in54(),
      Waveshare1in54g(),
      Waveshare2in13(),
      Waveshare2in13g(),
      Waveshare2in9(),
      Waveshare2in9b(),
      Waveshare2in7(),
      Waveshare4in2(),
      Waveshare7in5(),
      Waveshare7in5HD(),
      SantekEzSign2in13(),
    ];
