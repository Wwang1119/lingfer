import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../core/ai/ai_client.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/books_dao.dart';
import '../../../core/db/providers.dart';
import '../../../core/db/reader_dao.dart';
import '../../../core/db/tables.dart';
import '../../../core/errors/app_error.dart';
import '../../../core/storage/book_storage_paths.dart';
import '../domain/parsed_document.dart';
import 'import_service.dart';
import 'txt_importer.dart';

class ScanCancelToken {
  bool _cancelled = false;
  bool get isCancelled => _cancelled;
  void cancel() => _cancelled = true;
}

typedef OcrPageExtractor = Future<String> Function(String imagePath);

/// Multi-page camera & photo OCR import with offline fallback to raw OCR text,
/// progress reporting, cancellation, and append-page support (`T4.2`).
class ScanImportService {
  ScanImportService({
    required ImportService importService,
    required BooksDao booksDao,
    required ReaderDao readerDao,
    required AiClient aiClient,
    OcrPageExtractor? ocrExtractor,
  })  : _importService = importService,
        _booksDao = booksDao,
        _readerDao = readerDao,
        _aiClient = aiClient,
        _ocrExtractor = ocrExtractor ?? _defaultVisionOcr;

  final ImportService _importService;
  final BooksDao _booksDao;
  final ReaderDao _readerDao;
  final AiClient _aiClient;
  final OcrPageExtractor _ocrExtractor;

  static const MethodChannel _visionChannel = MethodChannel('lingfer/vision_ocr');
  static const Uuid _uuid = Uuid();

  static Future<String> _defaultVisionOcr(String imagePath) async {
    try {
      final text = await _visionChannel.invokeMethod<String>(
        'recognizeText',
        <String, dynamic>{'path': imagePath, 'language': 'en'},
      );
      return (text ?? '').trim();
    } on PlatformException catch (err) {
      throw LingferError(
        kind: LingferErrorKind.ocrUnavailable,
        userMessage: '图片文字识别失败，请换一张清晰度更高的照片试试。',
        cause: err,
      );
    }
  }

  Future<String?> importImagesAsBook({
    required List<String> imagePaths,
    required String title,
    void Function(int completed, int total)? onProgress,
    ScanCancelToken? cancelToken,
  }) async {
    final chapters = await _extractChaptersFromImages(
      imagePaths: imagePaths,
      startingPageNumber: 1,
      onProgress: onProgress,
      cancelToken: cancelToken,
    );
    if (cancelToken?.isCancelled ?? false) {
      return null;
    }
    if (chapters.isEmpty) {
      throw const LingferError(
        kind: LingferErrorKind.corruptedFile,
        userMessage: '未在所选图片中识别到英文文字，请换一张图片试试。',
      );
    }

    final bookId = _uuid.v4();
    return _importService.persistParsedDocument(
      bookId: bookId,
      parsed: ParsedDocument(
        title: title,
        author: 'Scanned Notes',
        chapters: chapters,
      ),
      sourceType: 'scan',
      filePath: '${BookStoragePaths.scanLogicalScheme}$bookId',
    );
  }

  Future<bool> appendImagesToScanBook({
    required String bookId,
    required List<String> imagePaths,
    void Function(int completed, int total)? onProgress,
    ScanCancelToken? cancelToken,
  }) async {
    final existingChapters = await _readerDao.getChaptersForBook(bookId);
    final existingParaCount = await _readerDao.countParagraphsForBook(bookId);
    final nextPageNum = existingChapters.length + 1;

    final addedChapters = await _extractChaptersFromImages(
      imagePaths: imagePaths,
      startingPageNumber: nextPageNum,
      onProgress: onProgress,
      cancelToken: cancelToken,
    );
    if ((cancelToken?.isCancelled ?? false) || addedChapters.isEmpty) {
      return false;
    }

    final book = await _booksDao.getBookById(bookId);
    if (book == null) {
      return false;
    }

    final chapterRows = <ChaptersCompanion>[];
    final paragraphRows = <ParagraphsCompanion>[];
    var globalParaIdx = existingParaCount;

    for (var i = 0; i < addedChapters.length; i++) {
      final chIdx = existingChapters.length + i;
      final chId = '$bookId:ch:$chIdx';
      final ch = addedChapters[i];
      chapterRows.add(
        ChaptersCompanion.insert(
          id: chId,
          bookId: bookId,
          index: chIdx,
          title: ch.title,
        ),
      );
      for (var pIdx = 0; pIdx < ch.paragraphs.length; pIdx++) {
        paragraphRows.add(
          ParagraphsCompanion.insert(
            id: ParagraphIdGenerator.generate(
              bookId: bookId,
              chapterIndex: chIdx,
              paragraphIndex: pIdx,
            ),
            bookId: bookId,
            chapterId: chId,
            index: globalParaIdx++,
            content: ch.paragraphs[pIdx],
          ),
        );
      }
    }

    await _booksDao.insertBookWithContent(
      book: BooksCompanion.insert(
        id: book.id,
        title: book.title,
        author: book.author,
        sourceType: book.sourceType,
        filePath: book.filePath,
        addedAt: book.addedAt,
      ),
      chapterEntries: chapterRows,
      paragraphEntries: paragraphRows,
    );
    return true;
  }

  Future<List<ParsedChapter>> _extractChaptersFromImages({
    required List<String> imagePaths,
    required int startingPageNumber,
    void Function(int completed, int total)? onProgress,
    ScanCancelToken? cancelToken,
  }) async {
    final chapters = <ParsedChapter>[];
    final total = imagePaths.length;

    for (var i = 0; i < total; i++) {
      if (cancelToken?.isCancelled ?? false) {
        return const <ParsedChapter>[];
      }
      final rawOcr = await _ocrExtractor(imagePaths[i]);
      if (cancelToken?.isCancelled ?? false) {
        return const <ParsedChapter>[];
      }

      if (rawOcr.trim().isNotEmpty) {
        var finalText = rawOcr;
        if (_aiClient.isConfigured) {
          try {
            finalText = await _aiClient.cleanupOcr(text: rawOcr);
          } catch (_) {
            // Offline or quota exhausted: use raw OCR text directly (`T4.2`).
            finalText = rawOcr;
          }
        }
        final parsed = TxtImporter.parseString(
          finalText,
          fallbackTitle: 'Page ${startingPageNumber + i}',
        );
        final allParas = parsed.chapters.expand((c) => c.paragraphs).toList();
        if (allParas.isNotEmpty) {
          chapters.add(
            ParsedChapter(
              title: 'Page ${startingPageNumber + i}',
              paragraphs: allParas,
            ),
          );
        }
      }
      onProgress?.call(i + 1, total);
    }
    return chapters;
  }
}

final scanImportServiceProvider = Provider<ScanImportService>((ref) {
  return ScanImportService(
    importService: ref.watch(importServiceProvider),
    booksDao: ref.watch(booksDaoProvider),
    readerDao: ref.watch(readerDaoProvider),
    aiClient: ref.watch(aiClientProvider),
  );
});
