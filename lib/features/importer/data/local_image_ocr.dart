import 'package:flutter/services.dart';

import '../../../app/strings.dart';
import '../../../core/errors/app_error.dart';

/// Shared offline text recognition for imported images and cropped PDF pages.
/// The native recognizer gets the selected script, never a remote URL.
abstract final class LocalImageOcr {
  static const _channel = MethodChannel('lingfer/vision_ocr');

  static Future<String> read(
    String imagePath, {
    String languageCode = 'en',
  }) async {
    final language = switch (languageCode) {
      'en' || 'zh' || 'ja' || 'eu' => languageCode,
      _ => 'auto',
    };
    try {
      final text = await _channel.invokeMethod<String>('recognizeText', {
        'path': imagePath,
        'language': language,
      });
      return (text ?? '').trim();
    } on PlatformException catch (error) {
      throw LingferError(
        kind: LingferErrorKind.ocrUnavailable,
        userMessage: error.code == 'UNSUPPORTED_LANGUAGE'
            ? LingferReaderStrings.ocrUnsupported
            : LingferReaderStrings.ocrUnavailable,
      );
    } on MissingPluginException {
      throw const LingferError(
        kind: LingferErrorKind.ocrUnavailable,
        userMessage: LingferReaderStrings.ocrUnavailable,
      );
    }
  }
}
