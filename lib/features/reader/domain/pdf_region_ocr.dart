import 'dart:io';
import 'dart:typed_data';
import 'dart:ui' as ui;

import 'package:path/path.dart' as p;

import '../../importer/data/local_image_ocr.dart';
import '../../importer/domain/pdf_page_layout.dart';

/// Raster work is separate from recognition so decoded images never have to
/// stay alive while the system processes the crop.
abstract final class PdfRegionOcr {
  static Future<String> read({
    required Uint8List pagePngBytes,
    required ui.Rect normalizedRect,
    required String languageCode,
  }) async {
    final data = await crop(pagePngBytes, normalizedRect);
    if (data == null) return '';
    final temp = await Directory.systemTemp.createTemp('lingfer_crop_');
    try {
      final image = File(p.join(temp.path, 'region.png'));
      await image.writeAsBytes(data, flush: true);
      final raw = await LocalImageOcr.read(
        image.path,
        languageCode: languageCode,
      );
      return joinPdfLines(raw);
    } finally {
      try {
        await temp.delete(recursive: true);
      } on FileSystemException {
        // The system may have reclaimed the temporary directory already.
      }
    }
  }

  static Future<Uint8List?> crop(Uint8List bytes, ui.Rect bounds) async {
    if (!bounds.isFinite || bounds.isEmpty || bytes.isEmpty) return null;
    final region = bounds.intersect(const ui.Rect.fromLTWH(0, 0, 1, 1));
    if (region.isEmpty) return null;
    ui.Codec? codec;
    ui.Image? image, cropped;
    ui.Picture? picture;
    try {
      codec = await ui.instantiateImageCodec(bytes);
      image = (await codec.getNextFrame()).image;
      final rect = ui.Rect.fromLTRB(
        (region.left * image.width).floorToDouble(),
        (region.top * image.height).floorToDouble(),
        (region.right * image.width).ceilToDouble(),
        (region.bottom * image.height).ceilToDouble(),
      );
      final recorder = ui.PictureRecorder();
      ui.Canvas(
        recorder,
      ).drawImageRect(image, rect, ui.Offset.zero & rect.size, ui.Paint());
      picture = recorder.endRecording();
      cropped = await picture.toImage(rect.width.toInt(), rect.height.toInt());
      final data = await cropped.toByteData(format: ui.ImageByteFormat.png);
      return data == null ? null : Uint8List.sublistView(data);
    } finally {
      cropped?.dispose();
      picture?.dispose();
      image?.dispose();
      codec?.dispose();
    }
  }
}
