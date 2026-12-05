import 'dart:io';
import 'dart:isolate';
import 'dart:typed_data';

import 'package:drift/drift.dart' show Value;
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';
import 'package:uuid/uuid.dart';

import '../../../core/db/app_database.dart';
import '../../../core/db/books_dao.dart';
import '../../../core/db/providers.dart';
import '../../../core/db/tables.dart';
import '../../../core/errors/app_error.dart';
import '../domain/parsed_document.dart';
import 'epub_importer.dart';
import 'pdf_importer.dart';
import 'txt_importer.dart';

/// Imports EPUB, TXT, and PDF files into app storage & SQLite (`T2.1` & `T4.1`).
class ImportService {
  ImportService({
    required BooksDao booksDao,
    PdfImporter? pdfImporter,
    Future<Directory> Function()? storageDirProvider,
  })  : _booksDao = booksDao,
        _pdfImporter = pdfImporter ?? const PdfImporter(),
        _storageDirProvider = storageDirProvider ?? _defaultBooksDir;

  final BooksDao _booksDao;
  final PdfImporter _pdfImporter;
  final Future<Directory> Function() _storageDirProvider;
  static const Uuid _uuid = Uuid();

  static Future<Directory> _defaultBooksDir() async {
    final support = await getApplicationSupportDirectory();
    final dir = Directory(p.join(support.path, 'LingferV2', 'Books'));
    await dir.create(recursive: true);
    return dir;
  }

  Future<String> importFromFile(
    File sourceFile, {
    String? overrideTitle,
    String? overrideAuthor,
  }) async {
    if (!sourceFile.existsSync()) {
      throw const LingferError(
        kind: LingferErrorKind.corruptedFile,
        userMessage: '找不到所选文件，可能已被移动或删除。请重新选择文件。',
      );
    }

    final ext = p.extension(sourceFile.path).toLowerCase();
    final baseTitle = overrideTitle ??
        p.basenameWithoutExtension(sourceFile.path).replaceAll('_', ' ').trim();
    final bytes = await sourceFile.readAsBytes();

    final String sourceType;
    final ParsedDocument parsed;

    if (ext == '.epub') {
      sourceType = 'epub';
      parsed = await Isolate.run(
        () => EpubImporter.parseBytes(bytes, fallbackTitle: baseTitle),
      );
    } else if (ext == '.txt') {
      sourceType = 'txt';
      parsed = await Isolate.run(
        () => TxtImporter.parseBytes(bytes, fallbackTitle: baseTitle),
      );
    } else if (ext == '.pdf') {
      sourceType = 'pdf';
      parsed = await _pdfImporter.parseFile(sourceFile, fallbackTitle: baseTitle);
    } else {
      throw const LingferError(
        kind: LingferErrorKind.unsupportedFormat,
        userMessage: '暂不支持该文件格式，请选择 EPUB、TXT 或 PDF 文件。',
      );
    }

    final bookId = _uuid.v4();
    final storageDir = await _storageDirProvider();
    await storageDir.create(recursive: true);

    final destPath = p.join(storageDir.path, '$bookId$ext');
    await File(destPath).writeAsBytes(bytes, flush: true);

    String? coverPath;
    if (parsed.coverBytes != null && parsed.coverBytes!.isNotEmpty) {
      coverPath = p.join(storageDir.path, '${bookId}_cover.img');
      await File(coverPath).writeAsBytes(parsed.coverBytes!, flush: true);
    }

    return persistParsedDocument(
      bookId: bookId,
      parsed: ParsedDocument(
        title: overrideTitle ?? parsed.title,
        author: overrideAuthor ?? parsed.author,
        chapters: parsed.chapters,
      ),
      sourceType: sourceType,
      filePath: destPath,
      coverPath: coverPath,
    );
  }

  Future<String> importEpubBytes({
    required Uint8List bytes,
    String? overrideTitle,
    String? overrideAuthor,
  }) async {
    final parsed = await Isolate.run(
      () => EpubImporter.parseBytes(
        bytes,
        fallbackTitle: overrideTitle ?? 'Untitled',
      ),
    );
    final bookId = _uuid.v4();
    final storageDir = await _storageDirProvider();
    await storageDir.create(recursive: true);

    final destPath = p.join(storageDir.path, '$bookId.epub');
    await File(destPath).writeAsBytes(bytes, flush: true);

    return persistParsedDocument(
      bookId: bookId,
      parsed: ParsedDocument(
        title: overrideTitle ?? parsed.title,
        author: overrideAuthor ?? parsed.author,
        chapters: parsed.chapters,
      ),
      sourceType: 'epub',
      filePath: destPath,
    );
  }

  Future<String> persistParsedDocument({
    required String bookId,
    required ParsedDocument parsed,
    required String sourceType,
    required String filePath,
    String? coverPath,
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
          ),
        );
        globalParagraphIdx++;
      }
    }

    final firstParaId = paragraphCompanions.isNotEmpty
        ? paragraphCompanions.first.id.value
        : null;

    await _booksDao.insertBookWithContent(
      book: BooksCompanion.insert(
        id: bookId,
        title: parsed.title,
        author: parsed.author,
        sourceType: sourceType,
        filePath: filePath,
        coverPath: Value<String?>(coverPath),
        addedAt: timestamp,
        progressParagraphId: Value<String?>(firstParaId),
      ),
      chapterEntries: chapterCompanions,
      paragraphEntries: paragraphCompanions,
    );

    return bookId;
  }

  Future<void> deleteBookAndFiles(Book book) async {
    await _booksDao.deleteBookCascade(book.id);
    for (final path in <String?>[book.filePath, book.coverPath]) {
      if (path != null && path.isNotEmpty) {
        final f = File(path);
        if (f.existsSync()) {
          try {
            await f.delete();
          } catch (_) {}
        }
      }
    }
  }
}

final importServiceProvider = Provider<ImportService>((ref) {
  return ImportService(
    booksDao: ref.watch(booksDaoProvider),
    pdfImporter: ref.watch(pdfImporterProvider),
  );
});
