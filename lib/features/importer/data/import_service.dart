import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:archive/archive.dart';
import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/books_dao.dart';
import '../../../core/db/providers.dart';
import '../../../core/db/tables.dart';
import '../../../core/errors/app_error.dart';
import '../../../core/storage/book_storage_paths.dart';
import '../domain/parsed_document.dart';
import 'epub_importer.dart';
import 'pdf_importer.dart';
import 'txt_importer.dart';

/// Validates file header magic bytes (`%PDF-`, EPUB ZIP, or plain text),
/// returning `'.pdf'`, `'.epub'`, `'.txt'`, or `null` if unsupported (e.g. `.docx`).
String? detectSupportedDocumentFormat(Uint8List bytes, {String fileName = ''}) {
  if (bytes.isEmpty) {
    return null;
  }
  final headLen = bytes.length < 1024 ? bytes.length : 1024;
  final prefix = latin1.decode(bytes.sublist(0, headLen), allowInvalid: true);
  if (prefix.contains('%PDF-')) {
    return '.pdf';
  }

  // ZIP magic `PK\x03\x04`: accept only authentic EPUBs, reject Office `.docx`/`.pptx`/`.xlsx`
  if (bytes.length >= 4 &&
      bytes[0] == 0x50 &&
      bytes[1] == 0x4B &&
      bytes[2] == 0x03 &&
      bytes[3] == 0x04) {
    try {
      final archive = ZipDecoder().decodeBytes(bytes, verify: false);
      final hasContainer = archive.files.any(
        (f) => f.name == 'META-INF/container.xml',
      );
      final hasEpubMime = archive.files.any((f) {
        if (f.name != 'mimetype' || !f.isFile) return false;
        final content = utf8.decode(
          f.content as List<int>,
          allowMalformed: true,
        );
        return content.contains('epub');
      });
      return (hasContainer || hasEpubMime) ? '.epub' : null;
    } catch (_) {
      return null;
    }
  }

  final lower = fileName.toLowerCase();
  final probeLen = bytes.length < 4096 ? bytes.length : 4096;
  var hasBinaryNul = false;
  for (var i = 0; i < probeLen; i++) {
    if (bytes[i] == 0) {
      hasBinaryNul = true;
      break;
    }
  }
  if (!hasBinaryNul && (lower.endsWith('.txt') || lower.isEmpty)) {
    return '.txt';
  }
  return null;
}

/// Imports EPUB, TXT, and PDF files into app storage & SQLite with SHA-256
/// deduplication (`T2.1`, `T4.1`, & Phase `B`).
class ImportService {
  ImportService({
    required BooksDao booksDao,
    PdfImporter? pdfImporter,
    Future<Directory> Function()? storageDirProvider,
  }) : _booksDao = booksDao,
       _pdfImporter = pdfImporter ?? const PdfImporter(),
       _storageDirProvider = storageDirProvider ?? _defaultBooksDir;

  final BooksDao _booksDao;
  final PdfImporter _pdfImporter;
  final Future<Directory> Function() _storageDirProvider;
  static const Uuid _uuid = Uuid();

  static Future<Directory> _defaultBooksDir() {
    return BookStoragePaths.initialize();
  }

  Future<Directory> _prepareStorageDir() async {
    final storageDir = await _storageDirProvider();
    await storageDir.create(recursive: true);
    BookStoragePaths.setBooksRootPath(storageDir.path);
    return storageDir;
  }

  Future<String> importFromFile(
    File sourceFile, {
    String? overrideTitle,
    String? overrideAuthor,
    bool preferFilenameAsTitle = false,
  }) async {
    if (!sourceFile.existsSync()) {
      throw const LingferError(
        kind: LingferErrorKind.corruptedFile,
        userMessage: '找不到所选文件，可能已被移动或删除。请重新选择文件。',
      );
    }

    final bytes = await sourceFile.readAsBytes();
    final contentHash = sha256.convert(bytes).toString();

    // SHA-256 deduplication (`Phase B`): reuse existing book & resume progress
    final existing = await _booksDao.getBookByContentHash(contentHash);
    if (existing != null) {
      await _booksDao.touchLastOpened(existing.id, DateTime.now());
      return existing.id;
    }

    final detectedExt = detectSupportedDocumentFormat(
      bytes,
      fileName: sourceFile.path,
    );
    if (detectedExt == null) {
      throw const LingferError(
        kind: LingferErrorKind.unsupportedFormat,
        userMessage: '不支持此格式，语渡目前仅支持打开 PDF、EPUB 与 TXT 文档。',
      );
    }

    final baseTitle = overrideTitle?.trim().isNotEmpty == true
        ? overrideTitle!.trim()
        : p
              .basenameWithoutExtension(sourceFile.path)
              .replaceAll('_', ' ')
              .trim();

    final String sourceType;
    final ParsedDocument parsed;

    if (detectedExt == '.epub') {
      sourceType = 'epub';
      parsed = await Isolate.run(
        () => EpubImporter.parseBytes(bytes, fallbackTitle: baseTitle),
      );
    } else if (detectedExt == '.txt') {
      sourceType = 'txt';
      parsed = await Isolate.run(
        () => TxtImporter.parseBytes(bytes, fallbackTitle: baseTitle),
      );
    } else {
      sourceType = 'pdf';
      parsed = await _pdfImporter.parseFile(
        sourceFile,
        fallbackTitle: baseTitle,
      );
    }

    final bookId = _uuid.v4();
    final storageDir = await _prepareStorageDir();

    final relativeFileName = '$bookId$detectedExt';
    final destPath = p.join(storageDir.path, relativeFileName);
    await File(destPath).writeAsBytes(bytes, flush: true);

    String? relativeCoverName;
    if (parsed.coverBytes != null && parsed.coverBytes!.isNotEmpty) {
      relativeCoverName = '${bookId}_cover.img';
      await File(
        p.join(storageDir.path, relativeCoverName),
      ).writeAsBytes(parsed.coverBytes!, flush: true);
    }

    final resolvedTitle = preferFilenameAsTitle && baseTitle.isNotEmpty
        ? baseTitle
        : (overrideTitle ?? parsed.title);

    final savedId = await persistParsedDocument(
      bookId: bookId,
      parsed: ParsedDocument(
        title: resolvedTitle,
        author: overrideAuthor ?? parsed.author,
        chapters: parsed.chapters,
      ),
      sourceType: sourceType,
      filePath: relativeFileName,
      coverPath: relativeCoverName,
      contentHash: contentHash,
    );

    if (sourceType == 'pdf' && relativeCoverName == null) {
      unawaited(_generatePdfThumbnailCover(bookId, destPath, storageDir));
    }
    return savedId;
  }

  Future<String> importEpubBytes({
    required Uint8List bytes,
    String? overrideTitle,
    String? overrideAuthor,
    String sourceType = 'catalog',
  }) async {
    final contentHash = sha256.convert(bytes).toString();
    final existing = await _booksDao.getBookByContentHash(contentHash);
    if (existing != null) {
      await _booksDao.touchLastOpened(existing.id, DateTime.now());
      return existing.id;
    }

    final parsed = await Isolate.run(
      () => EpubImporter.parseBytes(
        bytes,
        fallbackTitle: overrideTitle ?? 'Untitled',
      ),
    );
    final bookId = _uuid.v4();
    final storageDir = await _prepareStorageDir();

    final relativeFileName = '$bookId.epub';
    final destPath = p.join(storageDir.path, relativeFileName);
    await File(destPath).writeAsBytes(bytes, flush: true);

    String? relativeCoverName;
    if (parsed.coverBytes != null && parsed.coverBytes!.isNotEmpty) {
      relativeCoverName = '${bookId}_cover.img';
      await File(
        p.join(storageDir.path, relativeCoverName),
      ).writeAsBytes(parsed.coverBytes!, flush: true);
    }

    return persistParsedDocument(
      bookId: bookId,
      parsed: ParsedDocument(
        title: overrideTitle ?? parsed.title,
        author: overrideAuthor ?? parsed.author,
        chapters: parsed.chapters,
      ),
      sourceType: sourceType,
      filePath: relativeFileName,
      coverPath: relativeCoverName,
      contentHash: contentHash,
    );
  }

  Future<String> persistParsedDocument({
    required String bookId,
    required ParsedDocument parsed,
    required String sourceType,
    required String filePath,
    String? coverPath,
    String? contentHash,
    DateTime? now,
  }) async {
    final timestamp = now ?? DateTime.now();
    final chapterCompanions = <ChaptersCompanion>[];
    final paragraphCompanions = <ParagraphsCompanion>[];

    var globalParagraphIdx = 0;
    for (var cIdx = 0; cIdx < parsed.chapters.length; cIdx++) {
      final ch = parsed.chapters[cIdx];
      final chapterId = '$bookId:ch:$cIdx';
      chapterCompanions.add(
        ChaptersCompanion.insert(
          id: chapterId,
          bookId: bookId,
          index: cIdx,
          title: ch.title,
        ),
      );

      for (var pIdx = 0; pIdx < ch.paragraphs.length; pIdx++) {
        final paragraphId = ParagraphIdGenerator.generate(
          bookId: bookId,
          chapterIndex: cIdx,
          paragraphIndex: pIdx,
        );
        paragraphCompanions.add(
          ParagraphsCompanion.insert(
            id: paragraphId,
            bookId: bookId,
            chapterId: chapterId,
            index: globalParagraphIdx,
            content: ch.paragraphs[pIdx],
            sourcePdfPage: Value(ch.sourcePdfPages?[pIdx]),
          ),
        );
        globalParagraphIdx++;
      }
    }

    final firstParaId = paragraphCompanions.isNotEmpty
        ? paragraphCompanions.first.id.value
        : null;

    final storedFilePath = BookStoragePaths.toStoredRelativePath(filePath);
    final storedCoverPath = coverPath == null
        ? null
        : BookStoragePaths.toStoredRelativePath(coverPath);

    await _booksDao.insertBookWithContent(
      book: BooksCompanion.insert(
        id: bookId,
        title: parsed.title,
        author: parsed.author,
        sourceType: sourceType,
        filePath: storedFilePath,
        coverPath: Value<String?>(storedCoverPath),
        addedAt: timestamp,
        progressParagraphId: Value<String?>(firstParaId),
        contentHash: Value<String?>(contentHash),
      ),
      chapterEntries: chapterCompanions,
      paragraphEntries: paragraphCompanions,
    );

    return bookId;
  }

  Future<void> _generatePdfThumbnailCover(
    String bookId,
    String pdfPath,
    Directory storageDir,
  ) async {
    try {
      final png = await _pdfImporter.renderPagePng(
        path: pdfPath,
        pageIndex: 0,
        width: 540,
      );
      if (png != null && png.isNotEmpty) {
        final relativeCoverName = '${bookId}_cover.png';
        final coverFile = File(p.join(storageDir.path, relativeCoverName));
        await coverFile.writeAsBytes(png, flush: true);
        await _booksDao.updateBookCoverPath(
          bookId: bookId,
          coverPath: relativeCoverName,
        );
      }
    } catch (_) {
      // Fall back silently to generated cover if thumbnail rendering fails.
    }
  }

  /// Backfills missing covers for existing PDF/EPUB books and normalizes any
  /// legacy absolute paths in SQLite to relative filenames (`Phase D`).
  Future<void> generateMissingCoversInBackground() async {
    try {
      final storageDir = await _prepareStorageDir();
      final books = await _booksDao.getAllBooks();

      for (final b in books) {
        final normalizedFile = BookStoragePaths.toStoredRelativePath(
          b.filePath,
          booksRoot: storageDir.path,
        );
        final normalizedCover = b.coverPath == null
            ? null
            : BookStoragePaths.toStoredRelativePath(
                b.coverPath!,
                booksRoot: storageDir.path,
              );
        if (normalizedFile != b.filePath || normalizedCover != b.coverPath) {
          await _booksDao.updateBookStoragePaths(
            bookId: b.id,
            filePath: normalizedFile,
            coverPath: normalizedCover,
            updateCover: true,
          );
        }

        final resolvedCoverFile = BookStoragePaths.resolveFile(
          normalizedCover,
          booksRoot: storageDir.path,
        );
        final hasCover =
            resolvedCoverFile != null && resolvedCoverFile.existsSync();
        if (hasCover) continue;

        final srcFile = BookStoragePaths.resolveFile(
          normalizedFile,
          booksRoot: storageDir.path,
        );
        if (srcFile == null || !srcFile.existsSync()) continue;

        if (b.sourceType == 'pdf') {
          await _generatePdfThumbnailCover(b.id, srcFile.path, storageDir);
        } else if (b.sourceType == 'epub' || b.sourceType == 'catalog') {
          try {
            final bytes = await srcFile.readAsBytes();
            final parsed = await Isolate.run(
              () => EpubImporter.parseBytes(bytes, fallbackTitle: b.title),
            );
            if (parsed.coverBytes != null && parsed.coverBytes!.isNotEmpty) {
              final relativeCoverName = '${b.id}_cover.img';
              final cf = File(p.join(storageDir.path, relativeCoverName));
              await cf.writeAsBytes(parsed.coverBytes!, flush: true);
              await _booksDao.updateBookCoverPath(
                bookId: b.id,
                coverPath: relativeCoverName,
              );
            }
          } catch (_) {
            // Keep generated cover on failure.
          }
        }
      }
    } catch (_) {
      // Non-critical background task.
    }
  }

  Future<void> deleteBookAndFiles(Book book) async {
    final storageDir = await _prepareStorageDir();
    await _booksDao.deleteBookCascade(book.id);
    try {
      final f = BookStoragePaths.resolveFile(
        book.filePath,
        booksRoot: storageDir.path,
      );
      if (f != null && f.existsSync()) {
        await f.delete();
      }
      final cf = BookStoragePaths.resolveFile(
        book.coverPath,
        booksRoot: storageDir.path,
      );
      if (cf != null && cf.existsSync()) {
        await cf.delete();
      }
    } catch (_) {
      // Ignore file-system cleanup errors after DB cascade succeeds.
    }
  }
}

final importServiceProvider = Provider<ImportService>((ref) {
  return ImportService(
    booksDao: ref.watch(booksDaoProvider),
    pdfImporter: ref.watch(pdfImporterProvider),
  );
});
