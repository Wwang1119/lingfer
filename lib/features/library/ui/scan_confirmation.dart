import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../shared/widgets/widgets.dart';
import '../../settings/data/reading_prefs.dart';

String scanLanguageNotice(ReadingLanguage language, bool cleanup) {
  final name = switch (language) {
    ReadingLanguage.english => LingferStrings.langEnglish,
    ReadingLanguage.japanese => LingferStrings.langJapanese,
    ReadingLanguage.chinese => LingferStrings.langChinese,
    ReadingLanguage.european => LingferStrings.langEuropean,
    ReadingLanguage.other => LingferStrings.langOther,
  };
  return LingferShelfStrings.scanLanguage(
    name,
    cleanup: language.isEnglish && cleanup,
    other: language == ReadingLanguage.other,
  );
}

Future<bool> confirmPartialScan(
  BuildContext context,
  List<int> missing,
  int readable,
) async {
  if (!context.mounted) return false;
  return await showLingferPlatformAlertDialog(
        context: context,
        title: LingferShelfStrings.partialTitle,
        message: LingferShelfStrings.partialMessage(missing, readable),
        confirmLabel: LingferShelfStrings.continueScan,
        cancelLabel: LingferStrings.cancel,
      ) ==
      true;
}

String pickerFailure(String code, {required bool fromCamera}) => switch (code) {
  'camera_access_denied' ||
  'camera_access_restricted' => LingferShelfStrings.cameraDenied,
  'photo_access_denied' ||
  'photo_access_restricted' => LingferShelfStrings.galleryDenied,
  'no_available_camera' => LingferShelfStrings.missingCamera,
  _ =>
    fromCamera
        ? LingferShelfStrings.cameraFailed
        : LingferShelfStrings.galleryFailed,
};
