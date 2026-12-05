import 'dart:convert';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/errors/app_error.dart';
import '../domain/parsed_document.dart';
import '../domain/pdf_reflow_engine.dart';

/// Bridges Apple native `PDFKit` (`lingfer/pdf_kit`) with a pure-Dart literal
/// stream fallback for non-iOS test environments (`T4.1`).
class PdfImporter {
  const PdfImporter({MethodChannel? channel})
      : _channel = channel ?? const MethodChannel('lingfer/pdf_kit');

  final MethodChannel _channel;

  Future<ParsedDocument> parseFile(
    File pdfFile, {
    required String fallbackTitle,
  }) async {
    List<String>? extractedPages;
    String? docTitle;
    String? docAuthor;

    if (Platform.isIOS) {
      try {
        final raw = await _channel.invokeMapMethod<String, dynamic>(
          'extractPagesText',
          <String, dynamic>{'path': pdfFile.path},
        );
        if (raw != null) {
          final pagesList = raw['pages'];
          if (pagesList is List) {
            extractedPages = pagesList.map((e) => e.toString()).toList();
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

    extractedPages ??= _extractUncompressedPdfPagesFallback(
      await pdfFile.readAsBytes(),
    );

    if (extractedPages.every((p) => p.trim().isEmpty)) {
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

  Future<int> getPageCount(String path) async {
    if (!Platform.isIOS) {
      return 1;
    }
    final count = await _channel.invokeMethod<int>(
      'getPageCount',
      <String, dynamic>{'path': path},
    );
    return count ?? 1;
  }

  Future<Uint8List?> renderPagePng({
    required String path,
    required int pageIndex,
    double width = 1080,
  }) async {
    if (!Platform.isIOS) {
      return null;
    }
    return _channel.invokeMethod<Uint8List>(
      'renderPagePng',
      <String, dynamic>{
        'path': path,
        'pageIndex': pageIndex,
        'width': width,
      },
    );
  }

  static List<String> _extractUncompressedPdfPagesFallback(Uint8List bytes) {
    final header = bytes.length >= 5 ? ascii.decode(bytes.sublist(0, 5), allowInvalid: true) : '';
    if (!header.startsWith('%PDF-')) {
      throw const LingferError(
        kind: LingferErrorKind.corruptedFile,
        userMessage: '不是有效的 PDF 文件格式。换一个文件试试？',
      );
    }
    final raw = latin1.decode(bytes, allowInvalid: true);
    final btEtBlocks = RegExp(r'BT([\s\S]*?)ET').allMatches(raw);
    if (btEtBlocks.isEmpty) {
      return const <String>[];
    }
    final pages = <String>[];
    final literalRe = RegExp(r'\(((?:\\.|[^\\)])*)\)');
    for (final block in btEtBlocks) {
      final lines = <String>[];
      for (final m in literalRe.allMatches(block.group(1) ?? '')) {
        final s = (m.group(1) ?? '')
            .replaceAll(r'\(', '(')
            .replaceAll(r'\)', ')')
            .replaceAll(r'\n', '\n');
        if (s.trim().isNotEmpty) {
          lines.add(s);
        }
      }
      if (lines.isNotEmpty) {
        pages.add(lines.join('\n'));
      }
    }
    return pages;
  }
}

final pdfImporterProvider = Provider<PdfImporter>(
  (_) => const PdfImporter(),
);
