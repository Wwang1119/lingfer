part of 'import_service.dart';

/// Only remove files created by this import. The user's original is never
/// used as a deletion target, including when recovering old absolute paths.
Future<void> _discard(File file) async {
  try {
    if (await file.exists()) await file.delete();
  } on FileSystemException {
    // Preserve the primary import error.
  }
}

extension ManagedBookFiles on ImportService {
  Future<void> _storeCoverIfPresent(
    String bookId,
    File file,
    Uint8List bytes,
  ) async {
    if (await _booksDao.getBookById(bookId) == null) return;
    await file.writeAsBytes(bytes, flush: true);
    final retained = await _booksDao.transaction(() async {
      if (await _booksDao.getBookById(bookId) == null) return false;
      await _booksDao.updateBookCoverPath(
        bookId: bookId,
        coverPath: BookStoragePaths.toStoredRelativePath(file.path),
      );
      return true;
    });
    if (!retained) await _discard(file);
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
      if (png != null &&
          png.isNotEmpty &&
          BookStoragePaths.validManagedId(bookId)) {
        final relativeCoverName = '${bookId}_cover.png';
        final coverFile = File(p.join(storageDir.path, relativeCoverName));
        await _storeCoverIfPresent(bookId, coverFile, png);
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
          booksRoot: BookStoragePaths.booksRootPath,
        );
        final normalizedCover = b.coverPath == null
            ? null
            : BookStoragePaths.toStoredRelativePath(
                b.coverPath!,
                booksRoot: BookStoragePaths.booksRootPath,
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
          booksRoot: BookStoragePaths.booksRootPath,
        );
        final hasCover =
            resolvedCoverFile != null && resolvedCoverFile.existsSync();
        if (hasCover) continue;

        final srcFile = BookStoragePaths.resolveFile(
          normalizedFile,
          booksRoot: BookStoragePaths.booksRootPath,
        );
        if (srcFile == null || !srcFile.existsSync()) continue;

        if (b.sourceType == 'pdf') {
          await _generatePdfThumbnailCover(b.id, srcFile.path, storageDir);
        } else if (p.extension(srcFile.path).toLowerCase() == '.epub' &&
            (b.sourceType == 'epub' || b.sourceType == 'catalog')) {
          try {
            final bytes = await srcFile.readAsBytes();
            final parsed = await Isolate.run(
              () => EpubImporter.parseBytes(bytes, fallbackTitle: b.title),
            );
            if (parsed.coverBytes != null && parsed.coverBytes!.isNotEmpty) {
              if (!BookStoragePaths.validManagedId(b.id)) continue;
              final relativeCoverName = '${b.id}_cover.img';
              final cf = File(p.join(storageDir.path, relativeCoverName));
              await _storeCoverIfPresent(b.id, cf, parsed.coverBytes!);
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
    final current = await _booksDao.getBookById(book.id);
    if (current == null) return;
    await _booksDao.deleteBookCascade(book.id);
    if (!BookStoragePaths.validManagedId(book.id)) return;
    final expected = {
      for (final ext in ['.txt', '.epub', '.pdf']) '${book.id}$ext',
      '${book.id}_cover.img',
      '${book.id}_cover.png',
    };
    for (final stored in [current.filePath, current.coverPath]) {
      if (stored == null) continue;
      final name = BookStoragePaths.toStoredRelativePath(
        stored,
        booksRoot: BookStoragePaths.booksRootPath,
      );
      final base = p.posix.basename(name);
      final managed = File(p.join(storageDir.path, base));
      if (expected.contains(base) &&
          BookStoragePaths.toStoredRelativePath(managed.path) == name) {
        await _discard(managed);
      }
    }
  }
}
