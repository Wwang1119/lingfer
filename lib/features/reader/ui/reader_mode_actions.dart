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
import '../../lexicon/domain/lexicon_models.dart';
import '../../settings/data/reading_prefs.dart';
import '../../vocab/data/vocab_service.dart';
import '../domain/parallel_translation_queue.dart';
import '../domain/pdf_continuous_zoom_controller.dart';
import '../domain/reader_session_controller.dart';
import '../domain/reading_mode.dart';
import 'connected_word_lookup_sheet.dart';
import 'passage_comprehension_sheet.dart';
import 'reader_sheets.dart';
import 'reader_toolbar.dart';
import 'reflow_paragraph_viewport.dart';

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
    showGlossToggle: isEnglishLanguage,
    isEnglishLanguage: isEnglishLanguage,
    onReadingModeChanged: onReadingModeChanged,
    trailingAction: isPdfBook
        ? PdfModeTogglePill(
            isOriginalLayout: pdfOriginalMode,
            onChanged: onPdfModeChanged,
          )
        : trailingToolbarActionBuilder?.call(context, window.book),
    onBack: () => context.pop(),
    onOpenToc: () => LingferBottomSheetShell.show<void>(
      context: context,
      builder: (_) => TocBottomSheet(
        chapters: window.chapters,
        currentChapterIndex: window.activeChapterIndex,
        onSelectChapter: onJumpChapter,
      ),
    ),
    onOpenTypography: () => LingferBottomSheetShell.show<void>(
      context: context,
      barrierColor: LingferTokens.typographySheetScrim,
      builder: (_) => ReaderTypographySheet(
        isNativePdfView: isNativePdf,
        pdfZoomBridge: pdfZoomBridge,
        onSwitchToReflow: isNativePdf ? () => onPdfModeChanged(false) : null,
      ),
    ),
    onToggleGloss: onToggleInlineZh,
  );
}

Future<void> translateSingleParagraphInline({
  required WidgetRef ref,
  required Paragraph para,
  required Set<String> manuallyTranslatedIds,
  required Map<String, ParagraphTxState> expandedTranslations,
  required bool Function() isMounted,
  required VoidCallback onStateMutated,
}) async {
  manuallyTranslatedIds.add(para.id);
  expandedTranslations[para.id] = const ParagraphTxState(isLoading: true);
  onStateMutated();
  try {
    final zh = await ref.read(aiClientProvider).translate(text: para.content);
    if (isMounted()) {
      expandedTranslations[para.id] = ParagraphTxState(text: zh);
      onStateMutated();
    }
  } on LingferError catch (err) {
    if (isMounted()) {
      expandedTranslations[para.id] = ParagraphTxState(error: err.userMessage);
      onStateMutated();
    }
  } catch (_) {
    if (isMounted()) {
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
  await ref.read(booksDaoProvider).updateBookReadingMode(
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
  await ref.read(booksDaoProvider).updateBookShowInlineZh(
        bookId: window.book.id,
        showInlineZh: nextVal,
      );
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
  if (window == null || helper == null) return;
  final visibleIndices = positions
      .where((p) => p.itemTrailingEdge > 0 && p.itemLeadingEdge < 1)
      .map((p) => p.index)
      .toList()
    ..sort();
  helper.triggerPrefetchForVisibleIndices(
    window: window,
    visibleIndices: visibleIndices,
    onGlossesRefined: onStateMutated,
  );
  final prefs = ref.read(readingPrefsProvider);
  final mode = ReadingMode.resolveForBook(
    window.book,
    newBookDefaultOverride: ReadingMode.tryParse(prefs.newBookDefaultMode),
  );
  if (mode == ReadingMode.parallel) {
    final indices = visibleIndices.isEmpty
        ? List<int>.generate(window.windowParagraphs.length.clamp(0, 4), (i) => i)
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

double? resolveAndScheduleTopProgress({
  required String bookId,
  required ReaderWindowData? window,
  required ReaderSessionHelper? helper,
  required Iterable<ItemPosition> positions,
}) {
  if (window == null ||
      helper == null ||
      positions.isEmpty ||
      window.windowParagraphs.isEmpty) {
    return null;
  }
  ItemPosition? topItem;
  for (final pos in positions) {
    if (pos.itemTrailingEdge > 0 &&
        (topItem == null || pos.index < topItem.index)) {
      topItem = pos;
    }
  }
  if (topItem == null || topItem.index >= window.windowParagraphs.length) {
    return null;
  }
  final topPara = window.windowParagraphs[topItem.index];
  final pct = window.totalBookParagraphs <= 1
      ? 1.0
      : (topPara.index / (window.totalBookParagraphs - 1)).clamp(0.0, 1.0);
  helper.scheduleProgressSave(
    bookId: bookId,
    topParagraph: topPara,
    totalBookParagraphs: window.totalBookParagraphs,
  );
  return pct;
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
    onToggleHighlight: () => helper?.toggleHighlight(
      bookId: bookId,
      paragraphId: para.id,
    ),
  );
}

Future<void> openReaderWordLookupSheet({
  required BuildContext context,
  required WidgetRef ref,
  required String bookId,
  required TappedWordContext wordCtx,
  required Set<String> savedVocabLemmas,
  required ReadingMode activeMode,
  required List<Paragraph> paragraphs,
  required ReaderSessionHelper? helper,
  required ValueChanged<Paragraph> onTranslateParagraphFromLookup,
  String? overridePrefetchedSense,
}) async {
  final existingSource = await ref
      .read(vocabDaoProvider)
      .getVocabWithSourceByLemma(wordCtx.lemma);
  if (!context.mounted) {
    return;
  }
  Paragraph? hostPara;
  for (final p in paragraphs) {
    if (p.id == wordCtx.paragraphId) {
      hostPara = p;
      break;
    }
  }

  final saveState = VocabService.evaluateLookupSaveState(
    existing: existingSource,
    bookId: bookId,
    paragraphId: wordCtx.paragraphId,
    sentence: wordCtx.sentence,
  );
  final showPriorBanner = existingSource != null &&
      saveState == LookupVocabSaveState.canAddContext;

  await LingferBottomSheetShell.show<void>(
    context: context,
    builder: (_) => ConnectedWordLookupSheet(
      bookId: bookId,
      contextInfo: wordCtx,
      initiallySaved: saveState == LookupVocabSaveState.sameContextSaved,
      initialSaveState: saveState,
      closeOnSave: true,
      readingMode: activeMode,
      onTranslateParagraph: hostPara != null
          ? () => onTranslateParagraphFromLookup(hostPara!)
          : null,
      prefetchedSense: overridePrefetchedSense ??
          helper?.prefetchedContextSense(wordCtx.paragraphId, wordCtx.lemma),
      firstEncounterBookTitle:
          showPriorBanner ? existingSource.displaySourceTitle : null,
      firstEncounterSentence:
          showPriorBanner ? existingSource.entry.sentence : null,
      onMarkedKnown: () => helper?.invalidateGlossCache(),
    ),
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

  // Check SQLite paragraphs first to estimate target page without scanning every PDF page
  final allParas = await readerDao.getParagraphsForBookPaginated(
    bookId: book.id,
    offset: 0,
    limit: 5000,
  );
  if (allParas.isNotEmpty) {
    final idx = allParas.indexWhere((p) => captionRe.hasMatch(p.content));
    if (idx >= 0) {
      final est =
          ((idx / allParas.length) * pageCount).floor().clamp(0, pageCount - 1);
      for (final p in <int>[est, est - 1, est + 1]) {
        if (p < 0 || p >= pageCount) continue;
        final layout = await pdf.extractPageLayout(
          path: resolvedPdfPath,
          pageIndex: p,
        );
        if (captionRe.hasMatch(layout.pageText)) return p;
      }
      return est;
    }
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
  bool openGuideTab = false,
}) {
  return PassageComprehensionSheet.show(
    context: context,
    book: window.book,
    chapters: window.chapters,
    selectedText: selectedText,
    readingMode: activeMode,
    anchorParagraphId: anchorParagraphId,
    openGuideTab: openGuideTab,
  );
}
