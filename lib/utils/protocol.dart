import 'dart:io';
import 'dart:typed_data';

import 'package:convert/convert.dart';
import 'package:flutter_nfc_kit/flutter_nfc_kit.dart';
import 'package:fluttertoast/fluttertoast.dart';
import 'package:image/image.dart' as img;
import 'package:magicepaperapp/utils/epd/driver/waveform.dart';
import 'package:magicepaperapp/utils/epd/epd.dart';
import 'package:app_settings/app_settings.dart';
import 'package:magicepaperapp/utils/magic_epaper_firmware.dart';
import 'package:magicepaperapp/utils/nfc_settings_launcher.dart';
import 'package:magicepaperapp/l10n/app_localizations.dart';
import 'package:magicepaperapp/provider/getitlocator.dart';
import 'package:magicepaperapp/ndef_screen/services/nfc_availability_service.dart';
import 'app_logger.dart';

AppLocalizations get appLocalizations => getIt.get<AppLocalizations>();

typedef ProgressCallback = void Function(double progress, String status);
typedef TagDetectedCallback = void Function();

class Protocol {
  final fw = MagicEpaperFirmware();
  final Epd epd;
  final timeout = const Duration(seconds: 5);
  late Uint8List tagId;

  Protocol({required this.epd});

  Future<Uint8List> _transceive(int nfcvCmd, Uint8List msg) async {
    final raw = fw.tagChip.buildMessage(nfcvCmd, tagId, msg);
    return await FlutterNfcKit.transceive(raw, timeout: timeout);
  }

  Future<Uint8List> writeMsg(Uint8List msg) async {
    return await _transceive(fw.tagChip.writeMsgCmd, msg);
  }

  Future<Uint8List> _readDynCfg(int address) async {
    final raw = fw.tagChip.buildReadDynCfgCmd(tagId, address);
    return await FlutterNfcKit.transceive(raw, timeout: timeout);
  }

  Future<Uint8List> _writeDynCfg(int address, int value) async {
    final raw = fw.tagChip.buildWriteDynCfgCmd(tagId, address, value);
    return await FlutterNfcKit.transceive(raw, timeout: timeout);
  }

  Future<bool> hasI2cGatheredMsg() async {
    return ((await _readDynCfg(0x0d)).elementAt(1) & 0x04) != 0x04;
  }

  Future<Uint8List> enableEnergyHarvesting() async {
    return await _writeDynCfg(0x02, 0x01);
  }

  Future<void> _sleep() async {
    await Future.delayed(const Duration(milliseconds: 20));
  }

  Future<void> wait4msgGathered() async {
    var attempt = 4;
    while (attempt > 0) {
      try {
        if (await hasI2cGatheredMsg()) {
          return; // Exit successfully if message is gathered
        }
      } catch (e) {
        throw Exception("${appLocalizations.errorCheckingMessage}$e");
      }
      attempt--;
      await _sleep(); // Wait before the next attempt
    }

    // If the loop completes without returning, it means the attempts timed out
    throw Exception(appLocalizations.timeoutWaitingForI2cMessage);
  }

  Future<void> writeFrame(Uint8List id, Uint8List frame, int cmd,
      {ProgressCallback? onProgress}) async {
    final chunks = _split(data: frame);
    await writeMsg(
        Uint8List.fromList([fw.epdCmd, cmd])); // enter transmission 1
    await _sleep();
    for (int i = 0; i < chunks.length; i++) {
      Uint8List chunk = chunks[i];
      AppLogger.debug(
          "${appLocalizations.writingChunk}${i + 1}/${chunks.length} len ${chunk.lengthInBytes}: ${chunk.map((e) => e.toRadixString(16)).toList()}");

      await writeMsg(chunk);
      await wait4msgGathered();
      if (onProgress != null) {
        final progress = (i + 1) / chunks.length;
        onProgress(progress,
            "${appLocalizations.writingChunk}${i + 1}/${chunks.length}");
      }
    }
    AppLogger.info(appLocalizations.transferredSuccessfully);
  }

  List<Uint8List> _split({required Uint8List data, int chunkSize = 220}) {
    List<Uint8List> chunks = [];
    for (int i = 0; i < data.length; i += chunkSize) {
      int end = (i + chunkSize > data.length) ? data.length : i + chunkSize;
      Uint8List chunk =
          Uint8List.fromList([fw.epdSend, ...data.sublist(i, end)]);
      chunks.add(chunk);
    }
    return chunks;
  }

  Future<void> ensureNfcAvailable() async {
    final availability = await NFCAvailabilityService.checkAvailability();

    switch (availability) {
      case NFCAvailability.available:
        return;

      case NFCAvailability.disabled:
        if (Platform.isAndroid) {
          await NFCSettingsLauncher.openNFCSettings();
        } else if (Platform.isIOS) {
          await AppSettings.openAppSettings();
        }
        throw appLocalizations.nfcIsDisabledPleaseEnableIt;

      case NFCAvailability.not_supported:
        throw appLocalizations.thisDeviceDoesNotSupportNfc;
    }
  }

  Future<void> writeImages(
    img.Image image, {
    ProgressCallback? onProgress,
    TagDetectedCallback? onTagDetected,
    Waveform? waveform,
  }) async {
    await ensureNfcAvailable();
    onProgress?.call(0.0, appLocalizations.waitingForNfcTag);
    Fluttertoast.showToast(
        msg: appLocalizations.bringPhoneNearMagicEpaperHardware);
    AppLogger.info(appLocalizations.bringPhoneNearMagicEpaperHardware);

    final tag = await FlutterNfcKit.poll(timeout: timeout);
    var transferFailed = false;
    try {
      AppLogger.info(appLocalizations.gotTag);
      onTagDetected?.call();
      onProgress?.call(0.1, appLocalizations.tagDetectedInitializing);

      tagId = Uint8List.fromList(hex.decode(tag.id));
      if (tag.type != NFCTagType.iso15693) {
        throw appLocalizations.notMagicEpaperHardware;
      }

      onProgress?.call(0.15, appLocalizations.enablingEnergyHarvesting);
      await enableEnergyHarvesting();
      await Future.delayed(
          const Duration(seconds: 2)); // waiting for the power supply stable

      await epd.controller.init(this, waveform: waveform);

      onProgress?.call(0.2, appLocalizations.processingImageData);

      final epdColors = epd.extractEpaperColorFrames(image);
      final transmissionLines = epd.controller.transmissionLines.iterator;
      double baseProgress = 0.2;
      double frameProgressStep = 0.7 / epdColors.length;
      int frameIndex = 0;
      for (final c in epdColors) {
        transmissionLines.moveNext();
        final frameStartProgress =
            baseProgress + (frameIndex * frameProgressStep);
        await writeFrame(tagId, c, transmissionLines.current,
            onProgress: (chunkProgress, chunkStatus) {
          final totalProgress =
              frameStartProgress + (chunkProgress * frameProgressStep);
          onProgress?.call(totalProgress,
              "${appLocalizations.frame}${frameIndex + 1}/${epdColors.length}: $chunkStatus");
        });
        frameIndex++;
      }
      onProgress?.call(0.95, appLocalizations.refreshingDisplay);
      await writeMsg(Uint8List.fromList([fw.epdCmd, epd.controller.refresh]));
      onProgress?.call(1.0, appLocalizations.transferComplete);
    } catch (_) {
      transferFailed = true;
      rethrow;
    } finally {
      try {
        await FlutterNfcKit.finish();
      } catch (e, stackTrace) {
        if (!transferFailed) rethrow;
        AppLogger.warning('Failed to finish NFC session', e, stackTrace);
      }
    }
  }
}
