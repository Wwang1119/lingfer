import 'dart:async';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import '../../importer/data/scan_import_service.dart';
import '../../importer/data/v1_migration_service.dart';
import 'add_content_sheet.dart';
import 'booklist_sheet.dart';
import 'bookshelf_add_button.dart';
import 'bookshelf_sheets.dart';
import 'library_pickers.dart';
import 'photo_selection_preview_sheet.dart';
import 'populated_bookshelf_view.dart';

final booksStreamProvider = StreamProvider<List<Book>>(
  (ref) => ref.watch(booksDaoProvider).watchAllBooks(),
);

final dueReviewCountStreamProvider = StreamProvider<int>(
  (ref) => ref.watch(vocabDaoProvider).watchDueReviewCount(DateTime.now),
);

/// Bookshelf tab (`T2.2`, `T4.2`, `T4.3`, `Phase D`, & `P1` Scheme A):
/// Continue Reading, native iOS `UIMenu` / adaptive Android '+' menu, photo
/// selection preview, and 3-column shelf grid.
class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  final GlobalKey _addButtonKey = GlobalKey();
  BookshelfFilter _filter = BookshelfFilter.all;
  BookshelfSort _sort = BookshelfSort.recentRead;
  bool _isBusy = false;
  bool _isAddMenuOpen = false;
  String? _scanProgressText;
  ScanCancelToken? _scanCancelToken;
  String? _errorBanner;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      unawaited(
        ref.read(importServiceProvider).generateMissingCoversInBackground(),
      );
    });
  }

  Future<void> _pickAndImportFile() async {
    setState(() => _errorBanner = null);
    final String? pickedPath;
    try {
      pickedPath =
          await ref.read(libraryFilePickerProvider).pickVerifiedBookFile();
    } on PlatformException {
      if (mounted) {
        setState(() => _errorBanner = '无法打开系统文件选择器，请稍后重试。');
      }
      return;
    }
    if (pickedPath == null || !mounted) return;

    setState(() => _isBusy = true);
    try {
      final bookId = await ref
          .read(importServiceProvider)
          .importFromFile(File(pickedPath));
      if (mounted) context.push(LingferRoutes.readerPath(bookId));
    } on LingferError catch (err) {
      if (mounted) setState(() => _errorBanner = err.userMessage);
    } catch (_) {
      if (mounted) setState(() => _errorBanner = '导入失败，请检查文件后重试。');
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  Future<void> _captureCameraAndImport() async {
    setState(() => _errorBanner = null);
    final String? capturedPath;
    try {
      capturedPath =
          await ref.read(libraryImagePickerProvider).captureFromCamera();
    } on PlatformException catch (err) {
      _setImagePickerError(err, fromCamera: true);
      return;
    }
    if (capturedPath == null || !mounted) return;
    await _runScanImport(<String>[capturedPath]);
  }

  Future<void> _pickPhotosPreviewAndImport() async {
    setState(() => _errorBanner = null);
    final List<String> selectedPaths;
    try {
      selectedPaths =
          await ref.read(libraryImagePickerProvider).pickMultipleFromPhotos();
    } on PlatformException catch (err) {
      _setImagePickerError(err, fromCamera: false);
      return;
    }
    if (selectedPaths.isEmpty || !mounted) return;

    final confirmedPaths = await PhotoSelectionPreviewSheet.show(
      context: context,
      initialPaths: selectedPaths,
    );
    if (confirmedPaths == null || confirmedPaths.isEmpty || !mounted) return;
    await _runScanImport(confirmedPaths);
  }

  void _setImagePickerError(PlatformException err, {required bool fromCamera}) {
    if (!mounted) return;
    final msg = switch (err.code) {
      'camera_access_denied' => '请在系统设置中允许语渡访问相机后再试。',
      'photo_access_denied' => '请在系统设置中允许语渡访问相册后再试。',
      'no_available_camera' => '当前设备未检测到可用相机，可改用“从相册选取”。',
      _ => fromCamera ? '无法打开相机，请改用“从相册选取”重试。' : '无法打开相册，请稍后重试。',
    };
    setState(() => _errorBanner = msg);
  }

  Future<void> _runScanImport(List<String> imagePaths) async {
    final token = ScanCancelToken();
    setState(() {
      _isBusy = true;
      _scanCancelToken = token;
      _scanProgressText = '正在识字导入 0 / ${imagePaths.length} 页…';
    });

    try {
      final now = DateTime.now();
      final title =
          '拍照读物 ${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
      final bookId = await ref
          .read(scanImportServiceProvider)
          .importImagesAsBook(
            imagePaths: imagePaths,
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

  void _openCatalogSheet() {
    LingferBottomSheetShell.show<void>(
      context: context,
      useRootNavigator: true,
      builder: (_) => BooklistBottomSheet(
        onBookOpened: (id) => context.push(LingferRoutes.readerPath(id)),
      ),
    );
  }

  Future<void> _dispatchAddAction(BookshelfAddAction action) async {
    if (_isBusy || !mounted) return;
    switch (action) {
      case BookshelfAddAction.importFile:
        await _pickAndImportFile();
      case BookshelfAddAction.cameraOcr:
        await _captureCameraAndImport();
      case BookshelfAddAction.pickPhotos:
        await _pickPhotosPreviewAndImport();
      case BookshelfAddAction.browseCatalog:
        _openCatalogSheet();
    }
  }

  Future<void> _openFallbackAddMenu() async {
    if (_isBusy || _isAddMenuOpen || !mounted) return;
    setState(() => _isAddMenuOpen = true);
    BookshelfAddAction? selected;
    try {
      selected = await showBookshelfAddMenu(
        context: context,
        anchorKey: _addButtonKey,
      );
    } finally {
      if (mounted) setState(() => _isAddMenuOpen = false);
    }
    if (selected != null && mounted) {
      await _dispatchAddAction(selected);
    }
  }

  void _openBookMenu(BuildContext context, Book book) {
    showBookManagementMenu(
      context: context,
      book: book,
      onRename: () => LingferBottomSheetShell.show<void>(
        context: context,
        builder: (_) => RenameBookSheet(
          book: book,
          onSave: (title, author) => ref
              .read(booksDaoProvider)
              .updateBookMetadata(bookId: book.id, title: title, author: author),
        ),
      ),
      onDelete: () => _confirmDeleteBook(context, book),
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

  void _cycleSort() {
    HapticFeedback.selectionClick();
    setState(() {
      _sort = BookshelfSort
          .values[(_sort.index + 1) % BookshelfSort.values.length];
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final booksAsync = ref.watch(booksStreamProvider);
    final dueCount = ref.watch(dueReviewCountStreamProvider).asData?.value ?? 0;
    final migratedCount =
        ref.watch(v1MigrationBannerProvider).asData?.value ?? 0;
    final migrationReport =
        ref.watch(v1MigrationReportProvider).asData?.value;
    final isWide = MediaQuery.sizeOf(context).width >= 560;

    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        bottom: false,
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: LingferTokens.tabletShelfMaxWidth,
            ),
            child: Padding(
              padding: const EdgeInsets.symmetric(
                horizontal: LingferTokens.space24,
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: <Widget>[
                  const SizedBox(height: LingferTokens.space16),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: <Widget>[
                      Text(
                        LingferStrings.tabLibrary,
                        style: LingferTokens.largeDisplayTitleStyle(palette),
                      ),
                      TactileBookshelfAddButton(
                        anchorKey: _addButtonKey,
                        palette: palette,
                        isWide: isWide,
                        isBusy: _isBusy,
                        showSpinner: _isBusy && _scanProgressText == null,
                        isMenuOpen: _isAddMenuOpen,
                        onMenuVisibilityChanged: (open) {
                          if (mounted && _isAddMenuOpen != open) {
                            setState(() => _isAddMenuOpen = open);
                          }
                        },
                        onNativeActionSelected: (id) {
                          final action = BookshelfAddAction.tryParse(id);
                          if (action != null) unawaited(_dispatchAddAction(action));
                        },
                        onFallbackTap: _openFallbackAddMenu,
                      ),
                    ],
                  ),
                  if (_scanProgressText != null ||
                      migratedCount > 0 ||
                      (migrationReport?.hasRetryableFailures ?? false) ||
                      (migrationReport?.showUnsupportedNotice ?? false) ||
                      _errorBanner != null)
                    LibraryStatusBanners(
                      scanProgressText: _scanProgressText,
                      migratedCount: migratedCount,
                      errorBanner: _errorBanner,
                      onCancelScan: () => _scanCancelToken?.cancel(),
                      migrationReport: migrationReport,
                      onRetryMigration: () {
                        ref.invalidate(v1MigrationReportProvider);
                        ref.invalidate(v1MigrationBannerProvider);
                      },
                      onDismissPreservedNotice: () async {
                        await ref
                            .read(v1MigrationServiceProvider)
                            .dismissPreservedNotice();
                        ref.invalidate(v1MigrationReportProvider);
                      },
                    ),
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
                          : PopulatedBookshelfView(
                              allBooks: books,
                              filter: _filter,
                              sort: _sort,
                              dueReviewCount: dueCount,
                              onFilterChanged: (f) {
                                HapticFeedback.selectionClick();
                                setState(() => _filter = f);
                              },
                              onCycleSort: _cycleSort,
                              onOpenBook: (b) =>
                                  context.push(LingferRoutes.readerPath(b.id)),
                              onManageBook: (b) => _openBookMenu(context, b),
                              onOpenReview: () =>
                                  context.push(LingferRoutes.review),
                              onBrowseCatalog: _openCatalogSheet,
                              onOpenAddMenu: _openFallbackAddMenu,
                            ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
