import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart'
    show ScaffoldMessenger, SnackBar, SnackBarAction, SnackBarBehavior;
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';
import '../../../shared/widgets/widgets.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../../settings/data/reading_prefs.dart';
import '../../vocab/data/vocab_service.dart';
import '../../vocab/domain/vocab_profile_explainer.dart';
import '../domain/reader_session_controller.dart';
import '../domain/reading_mode.dart';
import 'connected_word_lookup_sheet.dart';
import 'selection_floating_capsule.dart';
import 'word_lookup_loader.dart';

export 'reader_typography_sheet.dart';

final readerHighlightsProvider = StreamProvider.autoDispose
    .family<Set<String>, String>(
      (ref, bookId) =>
          ref.watch(readerDaoProvider).watchHighlightedParagraphIds(bookId),
    );

void showReaderParagraphActionSheet({
  required BuildContext context,
  required bool currentlyHighlighted,
  required VoidCallback onTranslate,
  required VoidCallback onToggleHighlight,
  VoidCallback? onExplain,
  String paragraphText = '',
}) {
  LingferBottomSheetShell.show<void>(
    context: context,
    builder: (sheetCtx) => LingferBottomSheetShell(
      maxHeightFactor: 0.36,
      child: Center(
        child: SelectionFloatingCapsule(
          selectedText: paragraphText,
          isHighlighted: currentlyHighlighted,
          onTranslate: () {
            Navigator.of(sheetCtx).pop();
            onTranslate();
          },
          onExplain: () {
            Navigator.of(sheetCtx).pop();
            (onExplain ?? onTranslate)();
          },
          onToggleHighlight: () {
            Navigator.of(sheetCtx).pop();
            onToggleHighlight();
          },
          onDismiss: () => Navigator.of(sheetCtx).pop(),
        ),
      ),
    ),
  );
}

class EmptyReaderFallback extends StatelessWidget {
  const EmptyReaderFallback({
    required this.onBack,
    required this.onRetry,
    required this.loadFailed,
    super.key,
  });

  final VoidCallback onBack, onRetry;
  final bool loadFailed;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return SafeArea(
      child: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(LingferTokens.space24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: <Widget>[
              Text(
                loadFailed ? '暂时无法打开这本书' : '未找到这本书的正文',
                textAlign: TextAlign.center,
                style: TextStyle(
                  color: palette.ink,
                  fontSize: LingferTokens.fontSizeCardTitle,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: LingferTokens.space16),
              Text(
                loadFailed
                    ? '请重试。如果问题仍然存在，可以回到书架打开其他书。'
                    : '请回到书架检查书籍是否还在，或重新导入原文件。',
                textAlign: TextAlign.center,
                style: TextStyle(color: palette.inkSecondary),
              ),
              const SizedBox(height: LingferTokens.space16),
              CupertinoButton.filled(
                onPressed: onRetry,
                child: const Text('重试'),
              ),
              CupertinoButton(onPressed: onBack, child: const Text('返回')),
            ],
          ),
        ),
      ),
    );
  }
}

/// Shows a calm, non-blocking floating undo bar right after tapping `我认识` in
/// Reader so accidental taps can be reversed in 1 tap (`L2`: `「认识」可以撤销`).
void showMarkedKnownUndoSnackBar({
  required BuildContext context,
  required String displayWord,
  required Future<void> Function() onUndo,
}) {
  final messenger = ScaffoldMessenger.maybeOf(context);
  if (messenger == null) return;
  final palette = LingferAppTheme.paletteOf(context);
  messenger.hideCurrentSnackBar();
  messenger.showSnackBar(
    SnackBar(
      behavior: SnackBarBehavior.floating,
      duration: const Duration(seconds: 4),
      backgroundColor: palette.ink,
      margin: const EdgeInsets.fromLTRB(20, 0, 20, 24),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      content: Text(
        LingferProfileStrings.markedKnownUndoToast(displayWord),
        style: TextStyle(
          color: palette.onBrand,
          fontSize: LingferTokens.fontSizeCaption + 0.5,
        ),
      ),
      action: SnackBarAction(
        label: LingferProfileStrings.undoShortAction,
        textColor: palette.revisit,
        onPressed: () async {
          try {
            await onUndo();
          } catch (error) {
            if (!context.mounted || !messenger.mounted) return;
            messenger.showSnackBar(
              SnackBar(
                content: Text(
                  error is ReviewSnapshotChanged
                      ? LingferLookupStrings.undoStale
                      : LingferLookupStrings.writeFailed,
                ),
              ),
            );
          }
        },
      ),
    ),
  );
}

/// Computes a concise 1-line archive explanation for [ConnectedWordLookupSheet]
/// when a tapped word has known/saved status or repeated lookup/lapse history.
String? buildLookupSheetArchiveReason({
  required VocabProfile? profile,
  required bool isKnown,
  required bool isLearningInVocab,
  required int wordLevel,
  required ReadingPrefs prefs,
}) {
  final lookupDays = profile == null
      ? 0
      : countLookupDaysWithinWindow(profile.recentLookupDays, DateTime.now());
  final lapses = profile?.recentFirstAttemptLapses ?? 0;
  if (!isKnown && !isLearningInVocab && lookupDays < 2 && lapses == 0) {
    return null;
  }
  final exp = explainWordProfileAndGloss(
    profile: profile,
    isKnownOrMastered: isKnown,
    isLearningInVocab: isLearningInVocab,
    wordLevel: wordLevel,
    prefs: prefs,
  );
  return exp.glossReason;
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
  if (ModalRoute.of(context)?.isCurrent != true) return;
  final vocabSvc = ref.read(vocabServiceProvider);
  bool sameProfile() =>
      context.mounted &&
      identical(vocabSvc.vocabDao, ref.read(vocabServiceProvider).vocabDao);
  // Lock current paragraph layout BEFORE recording active lookup so crossing
  // the 2-day lookup threshold never causes the current paragraph to jump lines (`L3`).
  helper?.lockParagraphForLookup(wordCtx.paragraphId);
  await LingferBottomSheetShell.show<void>(
    context: context,
    builder: (_) => WordLookupLoader(
      word: wordCtx,
      owner: vocabSvc,
      prepare: (wordCtx, current) async {
        if (!sameProfile()) return null;
        final record = await vocabSvc.openWord(
          lemma: wordCtx.lemma,
          surface: wordCtx.surface,
          bookId: bookId,
        );
        final existingSource = record.memory?.stored;
        final profile = record.profile;
        if (!current() || !sameProfile()) return null;
        Paragraph? hostPara;
        for (final p in paragraphs) {
          if (p.id == wordCtx.paragraphId) {
            hostPara = p;
            break;
          }
        }
        if (hostPara == null && wordCtx.paragraphId.isNotEmpty) {
          try {
            final fromStorage = await ref
                .read(readerDaoProvider)
                .getParagraphById(wordCtx.paragraphId);
            if (!current() || !sameProfile()) return null;
            if (fromStorage?.bookId == bookId) hostPara = fromStorage;
          } catch (_) {
            // Source lookup is optional, e.g. a damaged or removed PDF.
          }
        }
        if (!current() || !sameProfile()) return null;
        final isMasteredVocab = existingSource?.isMastered ?? false;
        final isKnown = record.memory?.isKnown ?? false;
        final saveState = VocabService.evaluateLookupSaveState(
          existing: existingSource,
          bookId: bookId,
          paragraphId: wordCtx.paragraphId,
          sentence: wordCtx.sentence,
        );
        final showPriorBanner =
            existingSource != null &&
            saveState == LookupVocabSaveState.canAddContext;
        final archiveReason = buildLookupSheetArchiveReason(
          profile: profile,
          isKnown: isKnown,
          isLearningInVocab: savedVocabLemmas.contains(wordCtx.lemma),
          wordLevel: wordCtx.entry?.level ?? 0,
          prefs: ref.read(readingPrefsProvider),
        );

        return ConnectedWordLookupSheet(
          bookId: bookId,
          contextInfo: wordCtx,
          lookupMemory: record.memory,
          memoryUnavailable: record.memory == null,
          historySaved: record.historySaved,
          initiallySaved: saveState == LookupVocabSaveState.sameContextSaved,
          initiallyKnown: isKnown,
          initiallyMasteredVocab: isMasteredVocab,
          archiveReasonText: archiveReason,
          initialSaveState: saveState,
          closeOnSave: true,
          readingMode: activeMode,
          onTranslateParagraph: hostPara != null
              ? () => onTranslateParagraphFromLookup(hostPara!)
              : null,
          prefetchedSense:
              overridePrefetchedSense ??
              helper?.prefetchedContextSense(
                wordCtx.paragraphId,
                wordCtx.lemma,
              ),
          firstEncounterBookTitle: showPriorBanner
              ? existingSource.displaySourceTitle
              : null,
          firstEncounterSentence: showPriorBanner
              ? existingSource.entry.sentence
              : null,
          onVocabSaved: () =>
              helper?.refreshWindowAdaptiveSignals(forceUpdateVisible: true),
          onMarkedKnown: () =>
              helper?.refreshWindowAdaptiveSignals(forceUpdateVisible: true),
          onKnownCommitted: (committed) {
            if (!sameProfile()) return;
            showMarkedKnownUndoSnackBar(
              context: context,
              displayWord: wordCtx.lemma,
              onUndo: () async {
                if (!sameProfile()) return;
                await vocabSvc.writeLookup(
                  lemma: wordCtx.lemma,
                  expected: committed,
                  write: () => vocabSvc.undoMarkWordKnown(wordCtx.lemma),
                );
                if (sameProfile()) {
                  await helper?.refreshWindowAdaptiveSignals(
                    forceUpdateVisible: true,
                  );
                }
              },
            );
          },
          onUndidKnown: () =>
              helper?.refreshWindowAdaptiveSignals(forceUpdateVisible: true),
        );
      },
    ),
  );
}
