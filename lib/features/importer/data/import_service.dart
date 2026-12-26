import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:uuid/uuid.dart';

import '../../../core/books/catalog_epub_ids.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/books_dao.dart';
import '../../../core/db/providers.dart';
import '../../../core/db/tables.dart';
import '../../../core/errors/app_error.dart';
import '../../../core/storage/book_storage_paths.dart';
import '../../learning_sync/domain/learning_scope.dart';
import '../domain/parsed_document.dart';
import 'epub_importer.dart';
import 'pdf_importer.dart';
import 'txt_importer.dart';

part 'managed_book_files.dart';

/// The controller canceled before the SQLite commit point.
class ImportCancelled implements Exception {
  const ImportCancelled();
}

void _checkActive(bool Function()? cancelled) {
  if (cancelled?.call() == true) throw const ImportCancelled();
}

Future<ParsedDocument> _parseTextOrEpub(
  Uint8List bytes,
  String ext,
  String title,
) => Isolate.run(() async {
  if (ext == '.epub') {
    return EpubImporter.parseBytes(bytes, fallbackTitle: title);
  }
  return TxtImporter.parseBytes(bytes, fallbackTitle: title);
});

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
      EpubImporter.validatePackage(bytes);
      return '.epub';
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
    this.profile,
    Future<Directory> Function()? storageDirProvider,
  }) : _booksDao = booksDao,
       _pdfImporter = pdfImporter ?? const PdfImporter(),
       _storageDirProvider = storageDirProvider ?? _defaultBooksDir;

  final String? profile;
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
    final owner = profile;
    if (owner == null) return storageDir;
    if (!RegExp(r'^[a-f0-9]{64}$').hasMatch(owner)) {
      throw ArgumentError('Invalid profile');
    }
    final books = Directory(
      p.join(storageDir.path, 'profiles', owner, 'books'),
    );
    await books.create(recursive: true);
    if (!p.equals(
      await books.resolveSymbolicLinks(),
      p.join(
        await storageDir.resolveSymbolicLinks(),
        'profiles',
        owner,
        'books',
      ),
    )) {
      throw const FileSystemException('Invalid account shelf');
    }
    return books;
  }

  Future<String> importFromFile(
    File sourceFile, {
    String? overrideTitle,
    String? overrideAuthor,
    bool preferFilenameAsTitle = false,
    bool Function()? cancelled,
  }) async {
    _checkActive(cancelled);
    if (!sourceFile.existsSync()) {
      throw const LingferError(
        kind: LingferErrorKind.corruptedFile,
        userMessage: '找不到所选文件，可能已被移动或删除。请重新选择文件。',
      );
    }

    final handle = await sourceFile.open();
    late Uint8List head;
    try {
      head = await handle.read(4096);
    } finally {
      await handle.close();
    }
    final zip =
        head.length >= 4 &&
        head[0] == 0x50 &&
        head[1] == 0x4b &&
        head[2] == 3 &&
        head[3] == 4;
    final pdf =
        !zip && latin1.decode(head.take(1024).toList()).contains('%PDF-');
    if (!pdf && await sourceFile.length() > 150 * 1024 * 1024) {
      throw const LingferError(
        kind: LingferErrorKind.inputTooLong,
        userMessage: '这份文件超过 150 MB，建议拆分或压缩后再导入。',
      );
    }
    // Large PDFs are streamed to disk. Never retain a second full-length
    // byte array while PDFKit / PdfRenderer is processing the document.
    final bytes = pdf ? null : await sourceFile.readAsBytes();
    final ext = pdf
        ? '.pdf'
        // EPUB validation happens in the same background isolate as parsing.
        : zip
        ? '.epub'
        : detectSupportedDocumentFormat(bytes!, fileName: sourceFile.path);
    if (ext == null) {
      throw const LingferError(
        kind: LingferErrorKind.unsupportedFormat,
        userMessage: '请选择可阅读的 PDF、EPUB 或 TXT 文件。',
      );
    }
    final base = overrideTitle?.trim().isNotEmpty == true
        ? overrideTitle!.trim()
        : p
              .basenameWithoutExtension(sourceFile.path)
              .replaceAll('_', ' ')
              .trim();
    return _importDocument(
      bytes: bytes,
      pdfFile: pdf ? sourceFile : null,
      cancelled: cancelled,
      ext: ext,
      sourceType: ext.substring(1),
      fallbackTitle: base,
      overrideTitle: preferFilenameAsTitle && base.isNotEmpty
          ? base
          : overrideTitle,
      overrideAuthor: overrideAuthor,
    );
  }

  Future<String?> findExistingEdition(Iterable<String> digests) async {
    for (final digest in digests) {
      final book = await _booksDao.getBookByContentHash(digest);
      if (book != null) return book.id;
    }
    return null;
  }

  Future<String> importEpubBytes({
    required Uint8List bytes,
    String? overrideTitle,
    String? overrideAuthor,
    String sourceType = 'catalog',
    bool Function()? cancelled,
  }) => _importDocument(
    bytes: bytes,
    ext: '.epub',
    sourceType: sourceType,
    fallbackTitle: overrideTitle ?? 'Untitled',
    overrideTitle: overrideTitle,
    overrideAuthor: overrideAuthor,
    cancelled: cancelled,
  );

  Future<String> importTextBytes({
    required Uint8List bytes,
    required String title,
    required String author,
    String sourceType = 'catalog',
    bool Function()? cancelled,
  }) => _importDocument(
    bytes: bytes,
    ext: '.txt',
    sourceType: sourceType,
    fallbackTitle: title,
    overrideTitle: title,
    overrideAuthor: author,
    cancelled: cancelled,
  );

  Future<String> _importDocument({
    required String ext,
    required String sourceType,
    required String fallbackTitle,
    required Uint8List? bytes,
    File? pdfFile,
    String? overrideTitle,
    String? overrideAuthor,
    bool Function()? cancelled,
  }) async {
    _checkActive(cancelled);
    final contentHash = bytes == null
        ? (await sha256.bind(pdfFile!.openRead()).single).toString()
        : sha256.convert(bytes).toString();
    final existing = await _booksDao.getBookByContentHash(contentHash);
    _checkActive(cancelled);
    if (existing != null) {
      await _booksDao.touchLastOpened(existing.id, DateTime.now());
      return existing.id;
    }
    final id = _uuid.v4();
    final directory = await _prepareStorageDir();
    final main = File(p.join(directory.path, '$id$ext'));
    final cover = File(p.join(directory.path, '${id}_cover.img'));
    var committed = false;
    try {
      final ParsedDocument parsed;
      if (bytes != null) {
        parsed = await _parseTextOrEpub(bytes, ext, fallbackTitle);
        _checkActive(cancelled);
        await main.writeAsBytes(bytes, flush: true);
      } else {
        await pdfFile!.copy(main.path);
        if ((await sha256.bind(main.openRead()).single).toString() !=
            contentHash) {
          throw const LingferError(
            kind: LingferErrorKind.corruptedFile,
            userMessage: '复制时文件发生了变化，请重新选择。',
          );
        }
        parsed = await _pdfImporter.parseFile(
          main,
          fallbackTitle: fallbackTitle,
        );
      }
      _checkActive(cancelled);
      final hasCover = parsed.coverBytes?.isNotEmpty ?? false;
      if (hasCover) await cover.writeAsBytes(parsed.coverBytes!, flush: true);
      final savedId = await persistParsedDocument(
        bookId: id,
        parsed: ParsedDocument(
          title: overrideTitle ?? parsed.title,
          author: overrideAuthor ?? parsed.author,
          chapters: parsed.chapters,
        ),
        sourceType: sourceType,
        filePath: main.path,
        coverPath: hasCover ? cover.path : null,
        contentHash: contentHash,
        cancelled: cancelled,
      );
      committed = savedId == id;
      if (committed && sourceType == 'pdf' && !hasCover) {
        unawaited(_generatePdfThumbnailCover(id, main.path, directory));
      }
      return savedId;
    } finally {
      if (!committed) {
        await _discard(main);
        await _discard(cover);
      }
    }
  }

  Future<String> persistParsedDocument({
    required String bookId,
    required ParsedDocument parsed,
    required String sourceType,
    required String filePath,
    String? coverPath,
    String? contentHash,
    DateTime? now,
    bool Function()? cancelled,
  }) async {
    _checkActive(cancelled);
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

    if (paragraphCompanions.isEmpty) {
      throw const LingferError(
        kind: LingferErrorKind.corruptedFile,
        userMessage: '没有找到可阅读的正文或页面，请检查原文件。',
      );
    }
    final firstParaId = paragraphCompanions.first.id.value;

    final storedFilePath = BookStoragePaths.toStoredRelativePath(filePath);
    final storedCoverPath = coverPath == null
        ? null
        : BookStoragePaths.toStoredRelativePath(coverPath);

    // Independent imports may finish parsing the same file concurrently.
    // Check the digest again in the same write transaction as the insert.
    return _booksDao.transaction(() async {
      _checkActive(cancelled);
      if (contentHash != null) {
        final existing = await _booksDao.getBookByContentHash(contentHash);
        if (existing != null) return existing.id;
      }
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

      final catalogId = catalogEpubIds[contentHash];
      if (catalogId != null) {
        await _booksDao.copySamplePositions(bookId, catalogId);
      }
      _checkActive(cancelled);
      return bookId;
    });
  }
}

final importServiceProvider = Provider<ImportService>((ref) {
  return ImportService(
    booksDao: ref.watch(booksDaoProvider),
    profile: ref.watch(activeProfileProvider),
    pdfImporter: ref.watch(pdfImporterProvider),
  );
});
