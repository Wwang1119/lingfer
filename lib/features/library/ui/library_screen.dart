import 'dart:async';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/router.dart';
import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/ai/ai_client.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';
import '../../../core/errors/app_error.dart';
import '../../../shared/widgets/widgets.dart';
import '../../importer/data/import_service.dart';
import '../../importer/data/scan_import_service.dart';
import '../../importer/data/v1_migration_service.dart';
import '../../learning_sync/domain/learning_scope.dart';
import '../../reader/domain/reading_mode.dart';
import '../../settings/data/reading_prefs.dart';
import '../../vocab/data/review_schedule.dart';
import '../data/books_stream.dart';
import '../data/scan_recovery.dart';
import '../domain/shelf_mode.dart';
import 'add_content_sheet.dart';
import 'shelf_status_view.dart';
import 'booklist_sheet.dart';
import 'bookshelf_add_button.dart';
import 'bookshelf_sheets.dart';
import 'library_pickers.dart';
import 'legacy_recovery_sheet.dart';
import 'photo_selection_preview_sheet.dart';
import 'scan_confirmation.dart';
import 'scan_recovery_notice.dart';
import 'populated_bookshelf_view.dart';

export '../../vocab/data/review_schedule.dart'
    show dueReviewCountStreamProvider;

export '../data/books_stream.dart' show booksStreamProvider;

part 'library_scans.dart';

/// Bookshelf tab (`T2.2`, `T4.2`, `T4.3`, `Phase D`, & `P1` Scheme A):
/// Continue Reading, native iOS `UIMenu` / adaptive Android '+' menu, photo
/// selection preview, and 3-column shelf grid.
class LibraryScreen extends ConsumerStatefulWidget {
  const LibraryScreen({super.key});

  @override
  ConsumerState<LibraryScreen> createState() => _LibraryScreenState();
}

class _LibraryScreenState extends ConsumerState<LibraryScreen>
    with _ShelfScans {
  final GlobalKey _addButtonKey = GlobalKey();
  BookshelfFilter _filter = BookshelfFilter.all;
  BookshelfSort _sort = BookshelfSort.recentRead;
  bool _savingFile = false;
  bool _isAddMenuOpen = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted) return;
      unawaited(
        ref.read(importServiceProvider).generateMissingCoversInBackground(),
      );
    });
  }

  Future<void> _pickAndImportFile() async {
    final String? pickedPath;
    try {
      pickedPath = await ref
          .read(libraryFilePickerProvider)
          .pickVerifiedBookFile();
    } catch (_) {
      _showFailure(LingferShelfStrings.filePickerFailed);
      return;
    }
    if (pickedPath == null || !mounted) return;
    setState(() => _savingFile = true);

    try {
      final bookId = await ref
          .read(importServiceProvider)
          .importFromFile(File(pickedPath), cancelled: () => !mounted);
      if (mounted) context.push(LingferRoutes.readerPath(bookId));
    } on LingferError catch (err) {
      _showFailure(err.userMessage);
    } catch (_) {
      _showFailure(LingferShelfStrings.importFailed);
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
    if (action == BookshelfAddAction.browseCatalog) {
      _openCatalogSheet();
      return;
    }
    setState(() {
      _isBusy = true;
      _errorBanner = null;
    });
    try {
      switch (action) {
        case BookshelfAddAction.importFile:
          await _pickAndImportFile();
        case BookshelfAddAction.cameraOcr:
          await _pickPhotos(camera: true);
        case BookshelfAddAction.pickPhotos:
          await _pickPhotos(camera: false);
        case BookshelfAddAction.browseCatalog:
          break;
      }
    } catch (_) {
      _showFailure(LingferShelfStrings.importFailed);
    } finally {
      if (mounted) {
        setState(() {
          _savingFile = false;
          _isBusy = false;
        });
      }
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

  void _cycleSort() {
    HapticFeedback.selectionClick();
    setState(() {
      _sort =
          BookshelfSort.values[(_sort.index + 1) % BookshelfSort.values.length];
    });
  }

  Widget _notices() {
    final migration = ref.watch(v1MigrationReportProvider);
    return LibraryStatusBanners(
      scanProgressText: _scanProgressText,
      migratedCount: ref.watch(v1MigrationBannerProvider).asData?.value ?? 0,
      errorBanner: _errorBanner,
      onDismissError: () => setState(() => _errorBanner = null),
      onCancelScan: () => _scanCancelToken?.cancel(),
      migrationReport: migration.asData?.value,
      migrationFailed: migration.hasError,
      onRetryMigration: () {
        ref.invalidate(v1MigrationReportProvider);
        ref.invalidate(v1MigrationBannerProvider);
      },
      onOpenPreserved: _isBusy
          ? null
          : (files) => LegacyRecoverySheet.show(context, files),
      onDismissPreservedNotice: () async {
        try {
          await ref.read(v1MigrationServiceProvider).dismissPreservedNotice();
          if (mounted) ref.invalidate(v1MigrationReportProvider);
        } catch (_) {
          _showFailure(LingferShelfStrings.noticeFailed);
        }
      },
    );
  }

  Widget _header(LingferPalette palette, {required bool isWide}) {
    return Row(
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
          showSpinner: _savingFile,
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
    );
  }

  Widget _shelf() {
    final notices = Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _notices(),
        ScanRecoveryNotice(busy: _isBusy, onReview: _reviewRecovered),
      ],
    );
    final dueCount = ref.watch(shelfModeProvider) == ReadingMode.study
        ? ref.watch(dueReviewCountStreamProvider).asData?.value ?? 0
        : 0;
    return ref
        .watch(booksStreamProvider)
        .when(
          loading: () => ShelfStatusView(notices: notices, loading: true),
          error: (_, _) => ShelfStatusView(notices: notices),
          data: (books) => books.isEmpty
              ? EmptyShelfBooklistView(
                  notices: notices,
                  onBookOpened: (id) =>
                      context.push(LingferRoutes.readerPath(id)),
                )
              : PopulatedBookshelfView(
                  allBooks: books,
                  notices: notices,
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
                  onManageBook: (b) =>
                      manageShelfBook(context, ref, b, onFailure: _showFailure),
                  onOpenReview: () => context.push(LingferRoutes.review),
                  onBrowseCatalog: _openCatalogSheet,
                  onOpenAddMenu: _openFallbackAddMenu,
                ),
        );
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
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
              padding: EdgeInsets.symmetric(
                horizontal: LingferTokens.pageHorizontalPadding(context),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const SizedBox(height: LingferTokens.space16),
                  _header(
                    palette,
                    isWide: MediaQuery.sizeOf(context).width >= 560,
                  ),
                  const SizedBox(height: LingferTokens.space16),
                  Expanded(child: _shelf()),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
