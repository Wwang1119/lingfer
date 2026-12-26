import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:uuid/uuid.dart';

import '../../../app/strings.dart';
import '../../../core/ai/ai_client.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/books_dao.dart';
import '../../../core/db/providers.dart';
import '../../../core/db/reader_dao.dart';
import '../../../core/db/tables.dart';
import '../../../core/errors/app_error.dart';
import '../../../core/storage/book_storage_paths.dart';
import '../../settings/data/reading_prefs.dart';
import '../domain/parsed_document.dart';
import '../domain/pdf_page_layout.dart';
import 'import_service.dart';
import 'local_image_ocr.dart';

class ScanCancelToken {
  /// Bind cleanup permission when the camera or preview opens. A user can
  /// revoke it during OCR. A later opt-in applies only to a new selection.
  ScanCancelToken({AiClient? preview})
    : _preview = preview,
      _revision = preview?.consentRevision.value;

  final AiClient? _preview;
  final int? _revision;

  bool _mayClean(AiClient client) =>
      _preview == null ||
      (identical(_preview, client) &&
          client.consentRevision.value == _revision);

  final _cleanup = AiCancellation();
  bool get isCancelled => _cleanup.isCancelled;
  void cancel() => _cleanup.cancel();

  void _check() {
    if (isCancelled) throw const ImportCancelled();
  }
}

typedef OcrPageExtractor = Future<String> Function(String imagePath);
typedef ConfirmPartialScan =
    Future<bool> Function(List<int> missing, int readable);

class AppendedScan {
  const AppendedScan(this.firstParagraphId, this.pages);
  final String firstParagraphId;
  final int pages;
}

class _ScanPage {
  const _ScanPage(this.number, this.paragraphs);

  final int number;
  final List<String> paragraphs;

  ParsedChapter chapter([int offset = 0]) =>
      ParsedChapter(title: 'Page ${offset + number}', paragraphs: paragraphs);
}

/// OCR never holds a database lock. The commit step checks the original book
/// again and allocates its chapter and paragraph indices inside one transaction.
class ScanImportService {
  ScanImportService({
    required ImportService importService,
    required BooksDao booksDao,
    required ReaderDao readerDao,
    required AiClient aiClient,
    this.languageCode = 'en',
    OcrPageExtractor? ocrExtractor,
  }) : _importService = importService,
       _booksDao = booksDao,
       _readerDao = readerDao,
       _aiClient = aiClient,
       _ocrExtractor = ocrExtractor;

  final ImportService _importService;
  final BooksDao _booksDao;
  final ReaderDao _readerDao;
  final AiClient _aiClient;
  final String languageCode;
  final OcrPageExtractor? _ocrExtractor;

  static const Uuid _uuid = Uuid();

  Future<String?> importImagesAsBook({
    required List<String> imagePaths,
    required String title,
    void Function(int completed, int total)? onProgress,
    ScanCancelToken? cancelToken,
    ConfirmPartialScan? confirmPartial,
  }) => _newBook(
    imagePaths: imagePaths,
    title: title,
    onProgress: onProgress,
    cancelToken: cancelToken,
    confirmPartial: confirmPartial,
  );

  /// An explicit path for the guest's old scans. Preserving the source
  /// numbers also opts out of network processing at the point of OCR.
  Future<String?> recoverLegacyScan({
    required List<String> imagePaths,
    required List<int> legacyPageNumbers,
    required String title,
    void Function(int completed, int total)? onProgress,
    ScanCancelToken? cancelToken,
    ConfirmPartialScan? confirmPartial,
  }) => _newBook(
    imagePaths: List.unmodifiable(imagePaths),
    title: title,
    legacyPageNumbers: legacyPageNumbers,
    onProgress: onProgress,
    cancelToken: cancelToken,
    confirmPartial: confirmPartial,
  );

  Future<String?> _newBook({
    required List<String> imagePaths,
    required String title,
    List<int>? legacyPageNumbers,
    void Function(int completed, int total)? onProgress,
    ScanCancelToken? cancelToken,
    ConfirmPartialScan? confirmPartial,
  }) async {
    final token = cancelToken ?? ScanCancelToken();
    try {
      // A user can re-read preserved local photos without enabling cleanup
      // or overwriting any earlier migration, annotations or reading state.
      final numbers = legacyPageNumbers == null
          ? null
          : List<int>.unmodifiable(legacyPageNumbers);
      if (numbers != null) {
        if (numbers.length != imagePaths.length ||
            numbers.isEmpty ||
            numbers.first < 1) {
          throw ArgumentError('Missing original page numbers');
        }
        for (var i = 1; i < numbers.length; i++) {
          if (numbers[i] <= numbers[i - 1]) {
            throw ArgumentError('Unordered original pages');
          }
        }
      }
      final pages = await _read(
        imagePaths,
        token,
        onProgress,
        confirmPartial,
        original: numbers,
      );
      token._check();
      final bookId = _uuid.v4();
      return await _importService.persistParsedDocument(
        bookId: bookId,
        contentHash: numbers == null ? null : _recoveryHash(title, pages),
        parsed: ParsedDocument(
          title: title,
          author: numbers == null ? 'Scanned Notes' : '旧扫描册 · 本机识别',
          chapters: [for (final page in pages) page.chapter()],
        ),
        sourceType: 'scan',
        filePath: '${BookStoragePaths.scanLogicalScheme}$bookId',
        cancelled: () => token.isCancelled,
      );
    } on ImportCancelled {
      return null;
    }
  }

  String _recoveryHash(String title, List<_ScanPage> pages) {
    final input = jsonEncode([
      title,
      languageCode,
      for (final page in pages) [page.number, page.paragraphs],
    ]);
    return 'recovered-scan:${sha256.convert(utf8.encode(input))}';
  }

  Future<bool> appendImagesToScanBook({
    required String bookId,
    required List<String> imagePaths,
    void Function(int completed, int total)? onProgress,
    ScanCancelToken? cancelToken,
    ConfirmPartialScan? confirmPartial,
  }) async =>
      (await appendPages(
        bookId: bookId,
        imagePaths: imagePaths,
        onProgress: onProgress,
        cancelToken: cancelToken,
        confirmPartial: confirmPartial,
      )) !=
      null;

  Future<AppendedScan?> appendPages({
    required String bookId,
    Book? expected,
    required List<String> imagePaths,
    void Function(int completed, int total)? onProgress,
    ScanCancelToken? cancelToken,
    ConfirmPartialScan? confirmPartial,
  }) async {
    final token = cancelToken ?? ScanCancelToken();
    try {
      token._check();
      final before = await _booksDao.getBookById(bookId);
      if (before == null || before.sourceType != 'scan') return null;
      if (expected != null &&
          (expected.id != before.id ||
              expected.filePath != before.filePath ||
              expected.addedAt != before.addedAt)) {
        return null;
      }
      final pages = await _read(imagePaths, token, onProgress, confirmPartial);
      token._check();
      return await _booksDao.transaction(() async {
        token._check();
        final current = await _booksDao.getBookById(bookId);
        if (current == null ||
            current.sourceType != 'scan' ||
            current.filePath != before.filePath ||
            current.addedAt != before.addedAt) {
          return null;
        }
        return _append(bookId, pages, token);
      });
    } on ImportCancelled {
      return null;
    }
  }

  Future<AppendedScan> _append(
    String bookId,
    List<_ScanPage> pages,
    ScanCancelToken token,
  ) async {
    final old = await _readerDao.getChaptersForBook(bookId);
    var paragraphIndex = await _readerDao.countParagraphsForBook(bookId);
    var pageOffset = old.length;
    final pageNumber = RegExp(r'^Page (\d+)$');
    for (final chapter in old) {
      final label = pageNumber.firstMatch(chapter.title);
      final number = int.tryParse(label?.group(1) ?? '') ?? 0;
      if (number > pageOffset) pageOffset = number;
    }
    final chapterRows = <ChaptersCompanion>[];
    final paragraphRows = <ParagraphsCompanion>[];
    for (var i = 0; i < pages.length; i++) {
      final index = old.length + i;
      final chapterId = '$bookId:ch:$index';
      final chapter = pages[i].chapter(pageOffset);
      chapterRows.add(
        ChaptersCompanion.insert(
          id: chapterId,
          bookId: bookId,
          index: index,
          title: chapter.title,
        ),
      );
      for (var p = 0; p < chapter.paragraphs.length; p++) {
        paragraphRows.add(
          ParagraphsCompanion.insert(
            id: ParagraphIdGenerator.generate(
              bookId: bookId,
              chapterIndex: index,
              paragraphIndex: p,
            ),
            bookId: bookId,
            chapterId: chapterId,
            index: paragraphIndex++,
            content: chapter.paragraphs[p],
          ),
        );
      }
    }
    token._check();
    await _booksDao.batch((b) {
      b.insertAll(_booksDao.chapters, chapterRows);
      b.insertAll(_booksDao.paragraphs, paragraphRows);
    });
    token._check();
    return AppendedScan(paragraphRows.first.id.value, pages.length);
  }

  Future<List<_ScanPage>> _read(
    List<String> paths,
    ScanCancelToken token,
    void Function(int, int)? onProgress,
    ConfirmPartialScan? confirmPartial, {
    List<int>? original,
  }) async {
    final pages = <_ScanPage>[];
    final missing = <int>[];
    LingferError? recognitionFailure;
    // The existing cleanup prompt is only for English pages. Never start
    // sending a batch that was opened offline if consent changes mid-scan.
    final revision = _aiClient.consentRevision.value;
    final clean =
        original == null &&
        languageCode == 'en' &&
        _aiClient.isConfigured &&
        token._mayClean(_aiClient);
    for (var i = 0; i < paths.length; i++) {
      token._check();
      String raw;
      try {
        raw =
            await (_ocrExtractor?.call(paths[i]) ??
                LocalImageOcr.read(paths[i], languageCode: languageCode));
      } on LingferError catch (error) {
        token._check();
        if (error.kind != LingferErrorKind.ocrUnavailable) rethrow;
        recognitionFailure ??= error;
        raw = '';
      }
      token._check();
      var text = raw.trim();
      if (text.isNotEmpty &&
          clean &&
          _aiClient.consentRevision.value == revision) {
        try {
          final suggestion = await _aiClient.cleanupOcr(
            text: text,
            cancellation: token._cleanup,
          );
          if (suggestion.trim().isNotEmpty) text = suggestion;
        } catch (_) {
          // Keep the local text when cleanup is unavailable.
        }
      }
      token._check();
      final paragraphs = _paragraphs(text);
      final number = original?[i] ?? i + 1;
      if (paragraphs.isEmpty) {
        missing.add(number);
      } else {
        pages.add(_ScanPage(number, paragraphs));
      }
      onProgress?.call(i + 1, paths.length);
    }
    token._check();
    if (pages.isEmpty) {
      if (recognitionFailure != null) throw recognitionFailure;
      throw const LingferError(
        kind: LingferErrorKind.ocrUnavailable,
        userMessage: LingferShelfStrings.noScanText,
      );
    }
    if (missing.isNotEmpty) {
      if (confirmPartial == null ||
          !await confirmPartial(List.unmodifiable(missing), pages.length)) {
        throw const ImportCancelled();
      }
    }
    return pages;
  }

  static List<String> _paragraphs(String text) => [
    for (final block
        in text
            .replaceAll('\r\n', '\n')
            .replaceAll('\r', '\n')
            .split(RegExp(r'\n\s*\n')))
      if (block.trim().isNotEmpty) joinPdfLines(block),
  ];
}

final scanImportServiceProvider = Provider<ScanImportService>((ref) {
  return ScanImportService(
    importService: ref.watch(importServiceProvider),
    booksDao: ref.watch(booksDaoProvider),
    readerDao: ref.watch(readerDaoProvider),
    aiClient: ref.watch(aiClientProvider),
    languageCode: ref.watch(
      readingPrefsProvider.select((p) => p.readingLanguage.code),
    ),
  );
});
