import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../../app/router.dart';
import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';
import '../../../core/errors/app_error.dart';
import '../../../shared/widgets/widgets.dart';
import '../../importer/data/import_service.dart';
import '../../importer/data/scan_import_service.dart';
import '../../importer/data/v1_migration_service.dart';
import 'booklist_sheet.dart';
import 'continue_reading_card.dart';

final booksStreamProvider = StreamProvider<List<Book>>(
  (ref) => ref.watch(booksDaoProvider).watchAllBooks(),
);

final dueReviewCountStreamProvider = StreamProvider<int>(
  (ref) => ref.watch(vocabDaoProvider).watchDueReviewCount(DateTime.now),
);

/// Bookshelf tab (`T2.2`, `T4.2`, `T4.3`): Continue Reading card, 3-column grid,
/// file/PDF/OCR/booklist import, and empty-shelf curated booklist.
class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  final ImagePicker _imagePicker = ImagePicker();
  bool _isBusy = false;
  String? _scanProgressText;
  ScanCancelToken? _scanCancelToken;
  String? _errorBanner;

  Future<void> _pickAndImportFile() async {
    setState(() => _errorBanner = null);
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const <String>['epub', 'txt', 'pdf'],
    );
    final pickedPath = result?.files.singleOrNull?.path;
    if (pickedPath == null || !mounted) {
      return;
    }

    setState(() => _isBusy = true);
    try {
      final bookId = await ref
          .read(importServiceProvider)
          .importFromFile(File(pickedPath));
      if (mounted) {
        context.push(LingferRoutes.readerPath(bookId));
      }
    } on LingferError catch (err) {
      if (mounted) setState(() => _errorBanner = err.userMessage);
    } catch (_) {
      if (mounted) setState(() => _errorBanner = '导入失败，请检查文件后重试。');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _importFromImages({required bool fromCamera}) async {
    setState(() => _errorBanner = null);
    final List<XFile> files;
    if (fromCamera) {
      final one = await _imagePicker.pickImage(source: ImageSource.camera);
      files = one != null ? <XFile>[one] : const <XFile>[];
    } else {
      files = await _imagePicker.pickMultiImage();
    }
    if (files.isEmpty || !mounted) {
      return;
    }

    final token = ScanCancelToken();
    setState(() {
      _isBusy = true;
      _scanCancelToken = token;
      _scanProgressText = '正在识字导入 0 / ${files.length} 页…';
    });

    try {
      final now = DateTime.now();
      final title = '拍照读物 ${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      final bookId = await ref.read(scanImportServiceProvider).importImagesAsBook(
            imagePaths: files.map((f) => f.path).toList(),
            title: title,
            cancelToken: token,
            onProgress: (done, total) {
              if (mounted) {
                setState(() => _scanProgressText = '正在识字导入 $done / $total 页…');
              }
            },
          );
      if (mounted && bookId != null) {
        context.push(LingferRoutes.readerPath(bookId));
      }
    } on LingferError catch (err) {
      if (mounted) setState(() => _errorBanner = err.userMessage);
    } catch (_) {
      if (mounted) setState(() => _errorBanner = '拍照识字失败，请换清晰照片重试。');
    } finally {
      if (mounted) {
        setState(() {
          _isBusy = false;
          _scanProgressText = null;
          _scanCancelToken = null;
        });
      }
    }
  }

  void _showAddActionSheet(BuildContext context) {
    showCupertinoModalPopup<void>(
      context: context,
      builder: (popupCtx) => CupertinoActionSheet(
        title: const Text(LingferStrings.addContent),
        actions: <CupertinoActionSheetAction>[
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.of(popupCtx).pop();
              _pickAndImportFile();
            },
            child: const Text(LingferStrings.importFile),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.of(popupCtx).pop();
              _importFromImages(fromCamera: true);
            },
            child: const Text(LingferStrings.importFromCamera),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.of(popupCtx).pop();
              _importFromImages(fromCamera: false);
            },
            child: const Text(LingferStrings.importFromPhotos),
          ),
          CupertinoActionSheetAction(
            onPressed: () {
              Navigator.of(popupCtx).pop();
              LingferBottomSheetShell.show<void>(
                context: context,
                builder: (_) => BooklistBottomSheet(
                  onBookOpened: (id) =>
                      context.push(LingferRoutes.readerPath(id)),
                ),
              );
            },
            child: const Text(LingferStrings.browseBooklist),
          ),
        ],
        cancelButton: CupertinoActionSheetAction(
          isDefaultAction: true,
          onPressed: () => Navigator.of(popupCtx).pop(),
          child: const Text(LingferStrings.cancel),
        ),
      ),
    );
  }

  void _confirmDeleteBook(BuildContext context, Book book) {
    showCupertinoDialog<void>(
      context: context,
      builder: (dlgCtx) => CupertinoAlertDialog(
        title: const Text(LingferStrings.deleteBookTitle),
        content: Text('《${book.title}》\n${LingferStrings.deleteBookMessage}'),
        actions: <CupertinoDialogAction>[
          CupertinoDialogAction(
            onPressed: () => Navigator.of(dlgCtx).pop(),
            child: const Text(LingferStrings.cancel),
          ),
          CupertinoDialogAction(
            isDestructiveAction: true,
            onPressed: () async {
              Navigator.of(dlgCtx).pop();
              await ref.read(importServiceProvider).deleteBookAndFiles(book);
            },
            child: const Text(LingferStrings.delete),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final booksAsync = ref.watch(booksStreamProvider);
    final dueCount = ref.watch(dueReviewCountStreamProvider).asData?.value ?? 0;
    final migratedCount =
        ref.watch(v1MigrationBannerProvider).asData?.value ?? 0;

    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: LingferTokens.space24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: <Widget>[
              const SizedBox(height: LingferTokens.space16),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text(
                    LingferStrings.tabLibrary,
                    style: TextStyle(
                      color: palette.ink,
                      fontSize: LingferTokens.fontSizeLargeTitle,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  CupertinoButton(
                    padding: EdgeInsets.zero,
                    onPressed: _isBusy ? null : () => _showAddActionSheet(context),
                    child: _isBusy && _scanProgressText == null
                        ? const CupertinoActivityIndicator()
                        : Icon(
                            CupertinoIcons.add_circled_solid,
                            color: palette.brand,
                            size: LingferTokens.space32,
                          ),
                  ),
                ],
              ),
              if (_scanProgressText != null) ...<Widget>[
                const SizedBox(height: LingferTokens.space12),
                LingferSurfaceCard(
                  padding: const EdgeInsets.all(LingferTokens.space12),
                  child: Row(
                    children: <Widget>[
                      const CupertinoActivityIndicator(),
                      const SizedBox(width: LingferTokens.space12),
                      Expanded(child: Text(_scanProgressText!)),
                      CupertinoButton(
                        padding: EdgeInsets.zero,
                        onPressed: () => _scanCancelToken?.cancel(),
                        child: const Text(LingferStrings.cancel),
                      ),
                    ],
                  ),
                ),
              ],
              if (migratedCount > 0) ...<Widget>[
                const SizedBox(height: LingferTokens.space12),
                LingferSurfaceCard(
                  padding: const EdgeInsets.all(LingferTokens.space12),
                  child: Text(
                    LingferStrings.migratedBooksBanner(migratedCount),
                    style: TextStyle(
                      color: palette.brand,
                      fontSize: LingferTokens.fontSizeCaption,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
              ],
              if (_errorBanner != null) ...<Widget>[
                const SizedBox(height: LingferTokens.space12),
                LingferSurfaceCard(
                  padding: const EdgeInsets.all(LingferTokens.space12),
                  child: Text(
                    _errorBanner!,
                    style: TextStyle(
                      color: palette.danger,
                      fontSize: LingferTokens.fontSizeCaption,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: LingferTokens.space16),
              Expanded(
                child: booksAsync.when(
                  loading: () =>
                      const Center(child: CupertinoActivityIndicator()),
                  error: (_, _) => EmptyShelfBooklistView(
                    onBookOpened: (id) =>
                        context.push(LingferRoutes.readerPath(id)),
                  ),
                  data: (books) => books.isEmpty
                      ? EmptyShelfBooklistView(
                          onBookOpened: (id) =>
                              context.push(LingferRoutes.readerPath(id)),
                        )
                      : _PopulatedBookshelfView(
                          books: books,
                          dueReviewCount: dueCount,
                          onOpenBook: (b) =>
                              context.push(LingferRoutes.readerPath(b.id)),
                          onLongPressBook: (b) => _confirmDeleteBook(context, b),
                          onOpenReview: () => context.push(LingferRoutes.review),
                        ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _PopulatedBookshelfView extends StatelessWidget {
  const _PopulatedBookshelfView({
    required this.books,
    required this.dueReviewCount,
    required this.onOpenBook,
    required this.onLongPressBook,
    required this.onOpenReview,
  });

  final List<Book> books;
  final int dueReviewCount;
  final ValueChanged<Book> onOpenBook;
  final ValueChanged<Book> onLongPressBook;
  final VoidCallback onOpenReview;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return CustomScrollView(
      slivers: <Widget>[
        SliverToBoxAdapter(
          child: Padding(
            padding: const EdgeInsets.only(bottom: LingferTokens.space24),
            child: ContinueReadingCard(
              book: books.first,
              dueReviewCount: dueReviewCount,
              onOpenBook: () => onOpenBook(books.first),
              onOpenReview: onOpenReview,
            ),
          ),
        ),
        SliverGrid(
          gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
            crossAxisCount: 3,
            mainAxisSpacing: LingferTokens.space16,
            crossAxisSpacing: LingferTokens.space16,
            childAspectRatio: 0.56,
          ),
          delegate: SliverChildBuilderDelegate(
            (context, index) {
              final book = books[index];
              return GestureDetector(
                onTap: () => onOpenBook(book),
                onLongPress: () => onLongPressBook(book),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      child: GeneratedBookCover(
                        title: book.title,
                        author: book.author,
                        coverPath: book.coverPath,
                      ),
                    ),
                    const SizedBox(height: LingferTokens.space8),
                    Text(
                      book.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        color: palette.ink,
                        fontSize: LingferTokens.fontSizeCaption,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              );
            },
            childCount: books.length,
          ),
        ),
        const SliverToBoxAdapter(
          child: SizedBox(height: LingferTokens.space24),
        ),
      ],
    );
  }
}
