import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_error.dart';
import '../domain/parsed_document.dart';
import '../domain/pdf_page_layout.dart';
import '../domain/pdf_reflow_engine.dart';
import '../domain/pdf_xy_cut.dart';

/// Bridges native `lingfer/pdf_kit` (Apple `PDFKit` on iOS, `PdfRenderer` on Android)
/// with a pure-Dart PDF stream text extractor (supporting `/FlateDecode` zlib streams) (`T4.1`).
class PdfImporter {
  const PdfImporter({
    MethodChannel? channel,
    bool forceNativeChannelForTesting = false,
  }) : _channel = channel ?? const MethodChannel('lingfer/pdf_kit'),
       _forceNativeChannelForTesting = forceNativeChannelForTesting;

  final MethodChannel _channel;
  final bool _forceNativeChannelForTesting;

  bool get _supportsNativeChannel =>
      _forceNativeChannelForTesting || Platform.isIOS || Platform.isAndroid;

  Future<ParsedDocument> parseFile(
    File pdfFile, {
    required String fallbackTitle,
  }) async {
    List<String>? extractedPages;
    String? docTitle;
    String? docAuthor;

    if (_supportsNativeChannel) {
      try {
        final raw = await _channel.invokeMapMethod<String, dynamic>(
          'extractPagesText',
          <String, dynamic>{'path': pdfFile.path},
        );
        if (raw != null) {
          final pagesList = raw['pages'];
          if (pagesList is List) {
            extractedPages = pagesList
                .map((e) => e is String ? e : '')
                .toList();
          }
          final t = (raw['title'] as String? ?? '').trim();
          final a = (raw['author'] as String? ?? '').trim();
          if (t.isNotEmpty) docTitle = t;
          if (a.isNotEmpty) docAuthor = a;
        }
      } on PlatformException catch (err) {
        throw LingferError(
          kind: LingferErrorKind.corruptedFile,
          userMessage: '这份 PDF 打不开，可能文件损坏或受密码保护。换一个文件试试？',
          cause: err,
        );
      }
    }

    extractedPages ??= _extractPdfStreamsText(await pdfFile.readAsBytes());

    if (extractedPages.every((p) => p.trim().isEmpty)) {
      // Only a native parser that actually opened the file can confirm an
      // image-only PDF. Keep the original available for zoom and local OCR.
      if (_supportsNativeChannel && extractedPages.isNotEmpty) {
        return ParsedDocument(
          title: docTitle ?? fallbackTitle,
          author: docAuthor ?? '扫描 PDF',
          chapters: [
            ParsedChapter(
              title: '扫描页',
              // Empty anchors preserve the physical page without making UI
              // instructions searchable, translatable or part of the text.
              paragraphs: List.filled(extractedPages.length, ''),
              sourcePdfPages: List.generate(extractedPages.length, (i) => i),
            ),
          ],
        );
      }
      throw const LingferError(
        kind: LingferErrorKind.corruptedFile,
        userMessage: '这份 PDF 中未检出可抽取的文字层（可能是纯图片扫描件），建议改用“拍照/相册识字”导入。',
      );
    }

    return PdfReflowEngine.reflowPages(
      rawPages: extractedPages,
      fallbackTitle: docTitle ?? fallbackTitle,
      fallbackAuthor: docAuthor ?? 'PDF Paper',
    );
  }

  Future<int> getPageCount(String path) async =>
      await verifiedPageCount(path) ?? 1;

  /// Keep unknown coverage distinct from a verified single-page document.
  Future<int?> verifiedPageCount(String path) async {
    if (!_supportsNativeChannel) return null;
    try {
      final count = await _channel.invokeMethod<int>(
        'getPageCount',
        <String, dynamic>{'path': path},
      );
      return count != null && count > 0 ? count : null;
    } catch (_) {
      return null;
    }
  }

  Future<Uint8List?> renderPagePng({
    required String path,
    required int pageIndex,
    double width = 1080,
  }) async {
    if (!_supportsNativeChannel) {
      return null;
    }
    try {
      return await _channel.invokeMethod<Uint8List>(
        'renderPagePng',
        <String, dynamic>{'path': path, 'pageIndex': pageIndex, 'width': width},
      );
    } catch (_) {
      return null;
    }
  }

  Future<List<PdfPageDimension>> getDocumentPageSizes(String path) async {
    if (!_supportsNativeChannel) {
      return const <PdfPageDimension>[
        PdfPageDimension(width: 595, height: 842),
      ];
    }
    try {
      final raw = await _channel.invokeListMethod<dynamic>(
        'getDocumentPageSizes',
        <String, dynamic>{'path': path},
      );
      if (raw == null || raw.isEmpty) {
        final count = await verifiedPageCount(path);
        if (count == null) return const [];
        return List<PdfPageDimension>.filled(
          count,
          const PdfPageDimension(width: 595, height: 842),
        );
      }
      return raw
          .map((item) {
            final map = item is Map ? item : const <dynamic, dynamic>{};
            final width = (map['width'] as num?)?.toDouble() ?? 0;
            final height = (map['height'] as num?)?.toDouble() ?? 0;
            if (!width.isFinite ||
                !height.isFinite ||
                width <= 0 ||
                height <= 0) {
              return const PdfPageDimension(width: 595, height: 842);
            }
            return PdfPageDimension(width: width, height: height);
          })
          .toList(growable: false);
    } catch (_) {
      final count = await verifiedPageCount(path);
      if (count == null) return const [];
      return List<PdfPageDimension>.filled(
        count,
        const PdfPageDimension(width: 595, height: 842),
      );
    }
  }

  Future<PdfPageLayoutData> extractPageLayout({
    required String path,
    required int pageIndex,
    String languageCode = 'en',
  }) async {
    if (!_supportsNativeChannel) {
      return PdfPageLayoutData(
        pageIndex: pageIndex,
        pageText: '',
        words: const <PdfWordBox>[],
      );
    }
    try {
      final raw = await _channel.invokeMapMethod<String, dynamic>(
        'extractPageWords',
        <String, dynamic>{
          'path': path,
          'pageIndex': pageIndex,
          'language': languageCode,
        },
      );
      final pageText = (raw?['pageText'] as String?) ?? '';
      final rawWordsList =
          (raw?['words'] as List<dynamic>?) ?? const <dynamic>[];
      final rawWords = <RawPdfWord>[];
      for (final item in rawWordsList) {
        if (item is! Map) continue;
        final surface = (item['surface'] as String? ?? '').trim();
        if (surface.isEmpty) continue;
        rawWords.add(
          RawPdfWord(
            surface: surface,
            x: (item['x'] as num?)?.toDouble() ?? 0,
            y: (item['y'] as num?)?.toDouble() ?? 0,
            w: (item['w'] as num?)?.toDouble() ?? 0.01,
            h: (item['h'] as num?)?.toDouble() ?? 0.015,
            clearanceAbove: (item['clearanceAbove'] as num?)?.toDouble() ?? 0,
            leadingPunct: (item['leadingPunct'] as String?) ?? '',
            trailingPunct: (item['trailingPunct'] as String?) ?? '',
            suspectMerged: (item['suspectMerged'] as bool?) ?? false,
          ),
        );
      }
      return PdfXyCutAnalyzer.analyze(
        pageIndex: pageIndex,
        rawWords: rawWords,
        orderedPageText: pageText.trim().isNotEmpty ? pageText : null,
      );
    } catch (_) {
      return PdfPageLayoutData(
        pageIndex: pageIndex,
        pageText: '',
        words: const <PdfWordBox>[],
      );
    }
  }

  static List<String> _extractPdfStreamsText(Uint8List bytes) {
    final header = bytes.length >= 5
        ? ascii.decode(bytes.sublist(0, 5), allowInvalid: true)
        : '';
    if (!header.startsWith('%PDF-')) {
      throw const LingferError(
        kind: LingferErrorKind.corruptedFile,
        userMessage: '不是有效的 PDF 文件格式。换一个文件试试？',
      );
    }

    final raw = latin1.decode(bytes, allowInvalid: true);
    final decodedBuffers = <String>[raw];

    // Also decompress zlib `/FlateDecode` content streams
    final streamRe = RegExp(r'stream\r?\n([\s\S]*?)\r?\nendstream');
    for (final m in streamRe.allMatches(raw)) {
      final chunkStr = m.group(1);
      if (chunkStr == null || chunkStr.isEmpty) continue;
      try {
        final inflated = zlib.decode(latin1.encode(chunkStr));
        decodedBuffers.add(latin1.decode(inflated, allowInvalid: true));
      } catch (_) {
        // Non-zlib stream (e.g. image XObject); skip.
      }
    }

    final pages = <String>[];
    final literalRe = RegExp(r'\(((?:\\.|[^\\)])*)\)');
    for (final buf in decodedBuffers) {
      for (final block in RegExp(r'BT([\s\S]*?)ET').allMatches(buf)) {
        final pieces = <String>[];
        for (final m in literalRe.allMatches(block.group(1) ?? '')) {
          final s = (m.group(1) ?? '')
              .replaceAll(r'\(', '(')
              .replaceAll(r'\)', ')')
              .replaceAll(r'\n', '\n')
              .replaceAll(r'\r', ' ');
          if (s.trim().isNotEmpty) {
            pieces.add(s);
          }
        }
        if (pieces.isNotEmpty) {
          pages.add(pieces.join(' '));
        }
      }
    }
    return pages;
  }
}

final pdfImporterProvider = Provider<PdfImporter>((_) => const PdfImporter());
