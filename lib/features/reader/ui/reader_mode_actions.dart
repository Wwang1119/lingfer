import 'dart:io';

import 'package:drift/drift.dart' show Value;
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../../app/strings.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/ai/ai_client.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';
import '../../../core/db/reader_dao.dart';
import '../../../core/errors/app_error.dart';
import '../../../core/storage/book_storage_paths.dart';
import '../../../shared/widgets/widgets.dart';
import '../../importer/data/pdf_importer.dart';
import '../../settings/data/reading_prefs.dart';
import '../domain/parallel_translation_queue.dart';
import '../domain/pdf_continuous_zoom_controller.dart';
import '../domain/reader_session_controller.dart';
import '../domain/reading_mode.dart';
import 'passage_comprehension_sheet.dart';
import 'reader_sheets.dart';
import 'reader_contents_sheet.dart';
import '../domain/reader_location.dart';
import 'reader_toolbar.dart';
import '../domain/paragraph_translation.dart';

export 'reader_sheets.dart' show openReaderWordLookupSheet;

bool isNativePdfBookAvailable(ReaderWindowData? w) {
  if (w == null || w.book.sourceType != 'pdf') return false;
  if (!(Platform.isAndroid || Platform.isIOS)) return false;
  final p = BookStoragePaths.resolvePath(w.book.filePath);
  return p != null && File(p).existsSync();
}

/// Direct reader links may have no prior route on the navigation stack.
void leaveReader(BuildContext context) {
  final router = GoRouter.maybeOf(context);
  if (router != null) {
    if (router.canPop()) {
      router.pop();
    } else {
      router.go('/library');
    }
    return;
  }
  Navigator.maybeOf(context)?.maybePop();
}

Widget buildConfiguredReaderToolbar({
  required BuildContext context,
  required ReaderWindowData window,
  required bool visible,
  required double progressPercent,
  required bool showInlineZh,
  required ReadingMode activeMode,
  required bool isPdfBook,
  required bool pdfOriginalMode,
  required ValueChanged<bool> onPdfModeChanged,
  required ValueChanged<ReadingMode> onReadingModeChanged,
  required ValueChanged<int> onJumpChapter,
  required ValueChanged<bool> onPagingChanged,
  required ReaderLocation location,
  required ValueChanged<ReadingBookmark> onBookmark,
  VoidCallback? onReturn,
  VoidCallback? onGuide,
  VoidCallback? onReaderBack,
  required VoidCallback onToggleInlineZh,
  PdfViewZoomBridge? pdfZoomBridge,
  bool isEnglishLanguage = true,
  Widget? Function(BuildContext, Book)? trailingToolbarActionBuilder,
}) {
  final isNativePdf = isPdfBook && pdfOriginalMode;
  return ReaderToolbarOverlay(
    visible: visible,
    bookTitle: window.book.title,
    progressPercent: progressPercent,
    glossEnabled: showInlineZh,
    readingMode: activeMode,
    isNativePdfView: isNativePdf,
    showGlossToggle:
        isEnglishLanguage &&
        !window.isImageOnlyPdf &&
        (isNativePdf || activeMode.showWordMarks),
    isEnglishLanguage: isEnglishLanguage,
    onReadingModeChanged: onReadingModeChanged,
    trailingAction: isPdfBook && !window.isImageOnlyPdf
        ? PdfModeTogglePill(
            isOriginalLayout: pdfOriginalMode,
            onChanged: onPdfModeChanged,
          )
        : trailingToolbarActionBuilder?.call(context, window.book),
    onBack: onReaderBack ?? () => leaveReader(context),
    onOpenToc: () => LingferBottomSheetShell.show<void>(
      context: context,
      builder: (_) => ReaderContentsSheet(
        window: window,
        location: location,
        onChapter: onJumpChapter,
        onBookmark: onBookmark,
        onReturn: onReturn,
        onGuide: onGuide,
      ),
    ),
    onOpenTypography: () => LingferBottomSheetShell.show<void>(
      context: context,
      barrierColor: LingferTokens.typographySheetScrim,
      builder: (_) => ReaderTypographySheet(
        isNativePdfView: isNativePdf,
        pdfZoomBridge: pdfZoomBridge,
        horizontalPaging: window.horizontal,
        onPagingChanged: window.canPageHorizontally ? onPagingChanged : null,
        preview: location.excerpt,
        onSwitchToReflow: isNativePdf && !window.isImageOnlyPdf
            ? () => onPdfModeChanged(false)
            : null,
      ),
    ),
    onToggleGloss: onToggleInlineZh,
  );
}

Future<void> translateSingleParagraphInline({
  required WidgetRef ref,
  required Paragraph para,
  required AiCancellation cancellation,
  required Set<String> manuallyTranslatedIds,
  required Map<String, ParagraphTxState> expandedTranslations,
  required bool Function() isMounted,
  required VoidCallback onStateMutated,
}) async {
  manuallyTranslatedIds.add(para.id);
  final placeholder = ParagraphTxState.loading();
  expandedTranslations[para.id] = placeholder;
  bool current() =>
      isMounted() &&
      !cancellation.isCancelled &&
      identical(expandedTranslations[para.id], placeholder);
  onStateMutated();
  try {
    final zh = await ref
        .read(aiClientProvider)
        .translate(text: para.content, cancellation: cancellation);
    if (current()) {
      expandedTranslations[para.id] = ParagraphTxState(text: zh);
      onStateMutated();
    }
  } on LingferError catch (err) {
    if (current()) {
      expandedTranslations[para.id] = ParagraphTxState.failure(err);
      onStateMutated();
    }
  } catch (_) {
    if (current()) {
      expandedTranslations[para.id] = const ParagraphTxState(
        error: LingferStrings.paragraphTranslationFailed,
      );
      onStateMutated();
    }
  }
}

Future<ReaderWindowData> persistBookReadingMode({
  required WidgetRef ref,
  required ReaderWindowData window,
  required ReadingMode nextMode,
}) async {
  await ref
      .read(booksDaoProvider)
      .updateBookReadingMode(
        bookId: window.book.id,
        readingMode: nextMode.storageKey,
      );
  return window.copyWithBook(
    window.book.copyWith(readingMode: Value<String?>(nextMode.storageKey)),
  );
}

Future<ReaderWindowData> persistBookInlineZh({
  required WidgetRef ref,
  required ReaderWindowData window,
  required bool nextVal,
}) async {
  await ref
      .read(booksDaoProvider)
      .updateBookShowInlineZh(bookId: window.book.id, showInlineZh: nextVal);
  return window.copyWithBook(
    window.book.copyWith(showInlineZh: Value<bool?>(nextVal)),
  );
}

void dispatchViewportPrefetchAndParallel({
  required WidgetRef ref,
  required ReaderWindowData? window,
  required ReaderSessionHelper? helper,
  required ParallelTranslationQueue? parallelQueue,
  required Iterable<ItemPosition> positions,
  required Map<String, ParagraphTxState> targetTranslations,
  required VoidCallback onStateMutated,
}) {
  if (window == null || helper == null || window.isImageOnlyPdf) return;
  final visibleIndices =
      positions
          .where((p) => p.itemTrailingEdge > 0 && p.itemLeadingEdge < 1)
          .map((p) => p.index - window.firstIndex)
          .where((i) => i >= 0 && i < window.windowParagraphs.length)
          .toList()
        ..sort();

  final prefs = ref.read(readingPrefsProvider);
  final mode = ReadingMode.resolveForBook(
    window.book,
    newBookDefaultOverride: ReadingMode.tryParse(prefs.newBookDefaultMode),
  );
  if (mode.showWordMarks &&
      prefs.readingLanguage.isEnglish &&
      prefs.glossEnabled) {
    helper.triggerPrefetchForVisibleIndices(
      window: window,
      visibleIndices: visibleIndices,
      onGlossesRefined: onStateMutated,
    );
  } else {
    helper.cancelPrefetch();
  }
  if (mode == ReadingMode.parallel) {
    final indices = visibleIndices.isEmpty
        ? List<int>.generate(
            (window.windowParagraphs.length - window.initialScrollIndex).clamp(
              0,
              4,
            ),
            (i) => window.initialScrollIndex + i,
          )
        : visibleIndices;
    final ordered = indices
        .where((i) => i >= 0 && i < window.windowParagraphs.length)
        .map((i) => window.windowParagraphs[i])
        .toList(growable: false);
    parallelQueue?.enqueueVisible(
      ordered,
      targetMap: targetTranslations,
      onChanged: onStateMutated,
    );
  }
}

void dispatchReaderParagraphLongPress({
  required BuildContext context,
  required Paragraph para,
  required Set<String> highlights,
  required ReaderSessionHelper? helper,
  required String bookId,
  required void Function(Paragraph para, {bool openGuideTab}) onComprehend,
}) {
  showReaderParagraphActionSheet(
    context: context,
    paragraphText: para.content,
    currentlyHighlighted: highlights.contains(para.id),
    onTranslate: () => onComprehend(para, openGuideTab: false),
    onExplain: () => onComprehend(para, openGuideTab: true),
    onToggleHighlight: () =>
        helper?.toggleHighlight(bookId: bookId, paragraphId: para.id),
  );
}

/// Resolves the 0-based PDF page index defining `Figure N` or `Table N` (`Section 2.2`).
Future<int?> resolvePdfFigureOrTablePage({
  required WidgetRef ref,
  required ReaderWindowData window,
  required String kind,
  required int number,
}) {
  return resolvePdfFigureOrTablePageForBook(
    pdf: ref.read(pdfImporterProvider),
    readerDao: ref.read(readerDaoProvider),
    book: window.book,
    kind: kind,
    number: number,
  );
}

/// Testable implementation resolving relative [Book.filePath] via [BookStoragePaths].
Future<int?> resolvePdfFigureOrTablePageForBook({
  required PdfImporter pdf,
  required ReaderDao readerDao,
  required Book book,
  required String kind,
  required int number,
  String? booksRoot,
}) async {
  final resolvedPdfPath = BookStoragePaths.resolvePath(
    book.filePath,
    booksRoot: booksRoot,
  );
  if (resolvedPdfPath == null || resolvedPdfPath.isEmpty) return null;

  final pageCount = await pdf.getPageCount(resolvedPdfPath);
  if (pageCount <= 0) return null;

  final captionRe = RegExp(
    kind == 'table'
        ? r'^\s*Table\s+' + number.toString() + r'\b'
        : r'^\s*(?:Figure|Fig\.?)\s+' + number.toString() + r'\b',
    caseSensitive: false,
    multiLine: true,
  );

  final caption = await readerDao.findCaption(
    book.id,
    table: kind == 'table',
    number: number,
  );
  if (caption == null) return null;
  final page = caption.sourcePdfPage;
  if (page != null && page >= 0 && page < pageCount) return page;
  final count = await readerDao.countParagraphsForBook(book.id);
  if (count == 0) return null;
  // Older imports have no physical page mapping. Use an estimate only to
  // narrow the search. The page itself must contain the requested caption.
  final near = ((caption.index / count) * pageCount).floor().clamp(
    0,
    pageCount - 1,
  );
  for (final i in [near, near - 1, near + 1]) {
    if (i < 0 || i >= pageCount) continue;
    final layout = await pdf.extractPageLayout(
      path: resolvedPdfPath,
      pageIndex: i,
    );
    if (captionRe.hasMatch(layout.pageText)) return i;
  }
  return null;
}

/// Opens the unified Stage G3 `[译文 | 导读]` comprehension drawer (`Section 5.3`).
Future<void> openPassageComprehensionDrawer({
  required BuildContext context,
  required ReaderWindowData window,
  required ReadingMode activeMode,
  required String selectedText,
  String? anchorParagraphId,
  int? sourcePdfPage,
  bool openGuideTab = false,
}) {
  return PassageComprehensionSheet.show(
    context: context,
    book: window.book,
    chapters: window.chapters,
    selectedText: selectedText,
    readingMode: activeMode,
    anchorParagraphId: anchorParagraphId,
    sourcePdfPage: sourcePdfPage,
    openGuideTab: openGuideTab,
  );
}
