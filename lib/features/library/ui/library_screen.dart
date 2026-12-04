import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';
import '../../../core/errors/app_error.dart';
import '../../../shared/widgets/widgets.dart';
import '../../importer/data/import_service.dart';
import 'continue_reading_card.dart';

final booksStreamProvider = StreamProvider<List<Book>>(
  (ref) => ref.watch(booksDaoProvider).watchAllBooks(),
);

final dueReviewCountStreamProvider = StreamProvider<int>(
  (ref) => ref.watch(vocabDaoProvider).watchDueReviewCount(DateTime.now),
);

/// Bookshelf tab (`T2.2`): Continue Reading card, 3-column grid, file import, & deletion.
class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  bool _isImporting = false;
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

    setState(() => _isImporting = true);
    try {
      final bookId = await ref
          .read(importServiceProvider)
          .importFromFile(File(pickedPath));
      if (mounted) {
        context.push(LingferRoutes.readerPath(bookId));
      }
    } on LingferError catch (err) {
      if (mounted) {
        setState(() => _errorBanner = err.userMessage);
      }
    } catch (_) {
      if (mounted) {
        setState(() => _errorBanner = '导入失败，请检查文件是否完整后重试。');
      }
    } finally {
      if (mounted) {
        setState(() => _isImporting = false);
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
                    onPressed:
                        _isImporting ? null : () => _showAddActionSheet(context),
                    child: _isImporting
                        ? const CupertinoActivityIndicator()
                        : Icon(
                            CupertinoIcons.add_circled_solid,
                            color: palette.brand,
                            size: LingferTokens.space32,
                          ),
                  ),
                ],
              ),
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
                  error: (_, _) => _EmptyBookshelfView(
                    onImport: _pickAndImportFile,
                  ),
                  data: (books) => books.isEmpty
                      ? _EmptyBookshelfView(onImport: _pickAndImportFile)
                      : _PopulatedBookshelfView(
                          books: books,
                          dueReviewCount: dueCount,
                          onOpenBook: (b) =>
                              context.push(LingferRoutes.readerPath(b.id)),
                          onLongPressBook: (b) =>
                              _confirmDeleteBook(context, b),
                          onOpenReview: () => context.go(LingferRoutes.vocab),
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

class _EmptyBookshelfView extends StatelessWidget {
  const _EmptyBookshelfView({required this.onImport});

  final VoidCallback onImport;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return Center(
      child: LingferSurfaceCard(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              CupertinoIcons.book,
              color: palette.brand,
              size: LingferTokens.space32,
            ),
            const SizedBox(height: LingferTokens.space12),
            Text(
              LingferStrings.emptyLibraryTitle,
              style: TextStyle(
                color: palette.ink,
                fontSize: LingferTokens.fontSizeCardTitle,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: LingferTokens.space8),
            Text(
              LingferStrings.emptyLibrarySubtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: palette.inkSecondary,
                fontSize: LingferTokens.fontSizeCaption,
              ),
            ),
            const SizedBox(height: LingferTokens.space16),
            LingferPrimaryButton(
              label: LingferStrings.importFile,
              icon: CupertinoIcons.folder_badge_plus,
              onPressed: onImport,
            ),
          ],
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
