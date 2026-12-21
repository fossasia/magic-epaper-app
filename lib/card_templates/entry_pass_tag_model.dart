import 'dart:io';
import 'package:magicepaperapp/utils/app_logger.dart';
import 'package:path_provider/path_provider.dart';

class EntryPassTagModel {
  final String venueName;
  final String visitorName;
  final String passType;
  final String validDate;
  final String passId;
  final String qrData;
  final File? profileImage;

  EntryPassTagModel({
    required this.venueName,
    required this.visitorName,
    required this.passType,
    required this.validDate,
    required this.passId,
    required this.qrData,
    this.profileImage,
  });

  static Future<File?> persistProfileImage(
    File? photo, {
    Future<Directory> Function()? getDocumentsDirectory,
  }) async {
    if (photo == null || !await photo.exists()) {
      return null;
    }
    try {
      final docsDir =
          await (getDocumentsDirectory ?? getApplicationDocumentsDirectory)();
      final durableDir = Directory('${docsDir.path}/entry_pass_photos');
      if (await durableDir.exists() &&
          await photo.parent.resolveSymbolicLinks() ==
              await durableDir.resolveSymbolicLinks()) {
        return photo;
      }
      await durableDir.create(recursive: true);
      final name =
          photo.uri.pathSegments.isNotEmpty ? photo.uri.pathSegments.last : '';
      final dot = name.lastIndexOf('.');
      final ext = dot > 0 ? name.substring(dot) : '.png';
      final targetPath =
          '${durableDir.path}/entry_pass_${DateTime.now().microsecondsSinceEpoch}$ext';
      return await photo.copy(targetPath);
    } catch (e) {
      AppLogger.error('Failed to persist entry pass profile image: $e');
      return photo;
    }
  }

  Map<String, dynamic> toJson() => {
        'venueName': venueName,
        'visitorName': visitorName,
        'passType': passType,
        'validDate': validDate,
        'passId': passId,
        'qrData': qrData,
        if (profileImage != null) 'profileImagePath': profileImage!.path,
      };

  factory EntryPassTagModel.fromJson(Map<String, dynamic> json) {
    final path = json['profileImagePath'] as String?;
    return EntryPassTagModel(
      venueName: json['venueName'] as String? ?? '',
      visitorName: json['visitorName'] as String? ?? '',
      passType: json['passType'] as String? ?? '',
      validDate: json['validDate'] as String? ?? '',
      passId: json['passId'] as String? ?? '',
      qrData: json['qrData'] as String? ?? '',
      profileImage:
          (path != null && File(path).existsSync()) ? File(path) : null,
    );
  }
}
