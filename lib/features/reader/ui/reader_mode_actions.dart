import 'package:drift/drift.dart' show Value;
import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:scrollable_positioned_list/scrollable_positioned_list.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/ai/ai_client.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';
import '../../../core/errors/app_error.dart';
import '../../../shared/widgets/widgets.dart';
import '../../importer/data/pdf_importer.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../../settings/data/reading_prefs.dart';
import '../domain/parallel_translation_queue.dart';
import '../domain/reader_session_controller.dart';
import '../domain/reading_mode.dart';
import 'connected_word_lookup_sheet.dart';
import 'reader_sheets.dart';
import 'reflow_paragraph_viewport.dart';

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
  required ReadingMode mode,
  required Set<String> highlights,
  required ReaderSessionHelper? helper,
  required String bookId,
  required ValueChanged<Paragraph> onTranslate,
}) {
  if (mode.longPressOpensDirectDrawer) {
    onTranslate(para);
    return;
  }
  showReaderParagraphActionSheet(
    context: context,
    currentlyHighlighted: highlights.contains(para.id),
    onTranslate: () => onTranslate(para),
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

  await LingferBottomSheetShell.show<void>(
    context: context,
    builder: (_) => ConnectedWordLookupSheet(
      bookId: bookId,
      contextInfo: wordCtx,
      initiallySaved: savedVocabLemmas.contains(wordCtx.lemma),
      readingMode: activeMode,
      onTranslateParagraph: hostPara != null
          ? () => onTranslateParagraphFromLookup(hostPara!)
          : null,
      prefetchedSense: overridePrefetchedSense ??
          helper?.prefetchedContextSense(wordCtx.paragraphId, wordCtx.lemma),
      firstEncounterBookTitle: existingSource?.bookTitle,
      firstEncounterSentence: existingSource?.entry.sentence,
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
}) async {
  final pdf = ref.read(pdfImporterProvider);
  final pageCount = await pdf.getPageCount(window.book.filePath);
  if (pageCount <= 0) return null;

  final captionRe = RegExp(
    kind == 'table'
        ? r'^\s*Table\s+' + number.toString() + r'\b'
        : r'^\s*(?:Figure|Fig\.?)\s+' + number.toString() + r'\b',
    caseSensitive: false,
    multiLine: true,
  );

  // Check SQLite paragraphs first to estimate target page without scanning every PDF page
  final allParas = await ref
      .read(readerDaoProvider)
      .getParagraphsForBookPaginated(bookId: window.book.id, offset: 0, limit: 5000);
  if (allParas.isNotEmpty) {
    final idx = allParas.indexWhere((p) => captionRe.hasMatch(p.content));
    if (idx >= 0) {
      final est =
          ((idx / allParas.length) * pageCount).floor().clamp(0, pageCount - 1);
      for (final p in <int>[est, est - 1, est + 1]) {
        if (p < 0 || p >= pageCount) continue;
        final layout = await pdf.extractPageLayout(
          path: window.book.filePath,
          pageIndex: p,
        );
        if (captionRe.hasMatch(layout.pageText)) return p;
      }
      return est;
    }
  }
  return null;
}

/// Opens a quick passage translation sheet (upgraded in Stage G3 to full SSE `[译文 | 导读]` drawer).
Future<void> showPassageQuickTranslateSheet({
  required BuildContext context,
  required WidgetRef ref,
  required String selectedText,
  bool openGuideTab = false,
}) async {
  if (selectedText.trim().isEmpty) return;
  await LingferBottomSheetShell.show<void>(
    context: context,
    builder: (sheetCtx) {
      final palette = LingferAppTheme.paletteOf(sheetCtx);
      return LingferBottomSheetShell(
        title: openGuideTab
            ? LingferStrings.aiPassageGuide
            : LingferStrings.passageTranslationTab,
        maxHeightFactor: 0.62,
        child: FutureBuilder<String>(
          future: ref.read(aiClientProvider).translate(text: selectedText),
          builder: (ctx, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const Center(child: CupertinoActivityIndicator());
            }
            return SingleChildScrollView(
              child: Text(
                snap.data ?? LingferStrings.paragraphTranslationFailed,
                style: TextStyle(
                  color: palette.ink,
                  fontSize: LingferTokens.fontSizeBody,
                  height: 1.55,
                ),
              ),
            );
          },
        ),
      );
    },
  );
}
