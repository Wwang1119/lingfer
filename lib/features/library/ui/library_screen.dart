import 'dart:async';
import 'dart:io';

import 'package:file_picker/file_picker.dart';
import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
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
import 'add_content_sheet.dart';
import 'booklist_sheet.dart';
import 'bookshelf_sheets.dart';
import 'populated_bookshelf_view.dart';

final booksStreamProvider = StreamProvider<List<Book>>(
  (ref) => ref.watch(booksDaoProvider).watchAllBooks(),
);

final dueReviewCountStreamProvider = StreamProvider<int>(
  (ref) => ref.watch(vocabDaoProvider).watchDueReviewCount(DateTime.now),
);

/// Bookshelf tab (`T2.2`, `T4.2`, `T4.3`, & `Phase D`): Continue Reading card,
/// category filter (`全部 | 我的导入 | 精选原著`), sort order, rename, and 3-column grid.
class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen> {
  final ImagePicker _imagePicker = ImagePicker();
  BookshelfFilter _filter = BookshelfFilter.all;
  BookshelfSort _sort = BookshelfSort.recentRead;
  bool _isBusy = false;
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
    final FilePickerResult? result;
    try {
      result = await FilePicker.platform.pickFiles(
        type: FileType.custom,
        allowedExtensions: const <String>['epub', 'txt', 'pdf'],
      );
    } on PlatformException {
      if (mounted) {
        setState(() => _errorBanner = '无法打开系统文件选择器，请稍后重试。');
      }
      return;
    }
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
    try {
      if (fromCamera) {
        final XFile? one =
            await _imagePicker.pickImage(source: ImageSource.camera);
        files = one != null ? <XFile>[one] : const <XFile>[];
      } else {
        files = await _imagePicker.pickMultiImage();
      }
    } on PlatformException catch (err) {
      if (!mounted) return;
      final String msg;
      switch (err.code) {
        case 'camera_access_denied':
          msg = '请在系统设置中允许语渡访问相机后再试。';
        case 'photo_access_denied':
          msg = '请在系统设置中允许语渡访问相册后再试。';
        case 'no_available_camera':
          msg = '当前设备未检测到可用相机，可改用“从相册选图”。';
        default:
          msg = fromCamera ? '无法打开相机，请改用“从相册选图”重试。' : '无法打开相册，请稍后重试。';
      }
      setState(() => _errorBanner = msg);
      return;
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
      final title =
          '拍照读物 ${now.month.toString().padLeft(2, '0')}-${now.day.toString().padLeft(2, '0')}';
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
    LingferBottomSheetShell.show<void>(
      context: context,
      builder: (_) => AddContentSheet(
        onImportFile: _pickAndImportFile,
        onImportCamera: () => _importFromImages(fromCamera: true),
        onImportPhotos: () => _importFromImages(fromCamera: false),
        onBrowseCatalog: () => LingferBottomSheetShell.show<void>(
          context: context,
          builder: (_) => BooklistBottomSheet(
            onBookOpened: (id) => context.push(LingferRoutes.readerPath(id)),
          ),
        ),
      ),
    );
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

    final isWide = MediaQuery.sizeOf(context).width >= 560;
    final addTint = palette.brightness == Brightness.dark
        ? LingferTokens.brandTintDark
        : LingferTokens.brandTintLight;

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
                    style: TextStyle(
                      color: palette.ink,
                      fontSize: LingferTokens.fontSizeLargeTitle,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  CupertinoButton(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size(
                      LingferTokens.minTouchTarget,
                      LingferTokens.minTouchTarget,
                    ),
                    onPressed:
                        _isBusy ? null : () => _showAddActionSheet(context),
                    child: _isBusy && _scanProgressText == null
                        ? const CupertinoActivityIndicator()
                        : Container(
                            height: 42,
                            padding: EdgeInsets.symmetric(
                              horizontal: isWide ? 14 : 11,
                            ),
                            decoration: BoxDecoration(
                              color: addTint,
                              borderRadius: BorderRadius.circular(21),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Icon(
                                  CupertinoIcons.add,
                                  color: palette.brand,
                                  size: 20,
                                ),
                                if (isWide) ...<Widget>[
                                  const SizedBox(width: 6),
                                  Text(
                                    LingferStrings.addContent,
                                    style: TextStyle(
                                      color: palette.brand,
                                      fontSize: LingferTokens.fontSizeCaption + 1,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                  ),
                ],
              ),
              if (_scanProgressText != null ||
                  migratedCount > 0 ||
                  _errorBanner != null)
                LibraryStatusBanners(
                  scanProgressText: _scanProgressText,
                  migratedCount: migratedCount,
                  errorBanner: _errorBanner,
                  onCancelScan: () => _scanCancelToken?.cancel(),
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
                          onFilterChanged: (f) => setState(() => _filter = f),
                          onCycleSort: _cycleSort,
                          onOpenBook: (b) =>
                              context.push(LingferRoutes.readerPath(b.id)),
                          onManageBook: (b) => _openBookMenu(context, b),
                          onOpenReview: () => context.push(LingferRoutes.review),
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
