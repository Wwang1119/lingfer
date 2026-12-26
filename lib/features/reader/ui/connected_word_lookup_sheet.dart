import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../core/ai/ai_client.dart';
import '../../../core/db/providers.dart';
import '../../../core/db/tables.dart';
import '../../../core/errors/app_error.dart';
import '../../../shared/widgets/widgets.dart';
import '../../lexicon/data/lexicon_repository.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../../settings/data/reading_prefs.dart';
import '../../settings/ui/settings_privacy_sheet.dart';
import '../../vocab/data/vocab_service.dart';
import '../domain/reading_mode.dart';
import 'word_lookup_sheet.dart';

/// Stateful wrapper around [WordLookupSheet] showing instant prefetched
/// `paragraph_sense`, supporting multi-context `再存这个例句`, and returning
/// directly to the paper on save when [closeOnSave] is `true` (`L1`).
class ConnectedWordLookupSheet extends ConsumerStatefulWidget {
  const ConnectedWordLookupSheet({
    required this.bookId,
    required this.contextInfo,
    required this.initiallySaved,
    required this.onMarkedKnown,
    this.initiallyKnown = false,
    this.initiallyMasteredVocab = false,
    this.onUndidKnown,
    this.onVocabSaved,
    this.archiveReasonText,
    this.initialSaveState,
    this.closeOnSave = false,
    this.readingMode = ReadingMode.reading,
    this.onTranslateParagraph,
    this.prefetchedSense,
    this.firstEncounterBookTitle,
    this.firstEncounterSentence,
    super.key,
  });

  final String bookId;
  final TappedWordContext contextInfo;
  final bool initiallySaved;
  final bool initiallyKnown;
  final bool initiallyMasteredVocab;
  final LookupVocabSaveState? initialSaveState;
  final bool closeOnSave;
  final VoidCallback onMarkedKnown;
  final VoidCallback? onUndidKnown;
  final VoidCallback? onVocabSaved;
  final String? archiveReasonText;
  final ReadingMode readingMode;
  final VoidCallback? onTranslateParagraph;
  final String? prefetchedSense;
  final String? firstEncounterBookTitle;
  final String? firstEncounterSentence;

  @override
  ConsumerState<ConnectedWordLookupSheet> createState() =>
      _ConnectedWordLookupSheetState();
}

class _ConnectedWordLookupSheetState
    extends ConsumerState<ConnectedWordLookupSheet> {
  String? _aiSense;
  String? _aiNote;
  String? _aiError;
  bool _isLoadingAi = false;
  bool _canRetryAi = false;
  bool _canReviewConsent = false;
  AiCancellation? _request;
  late LookupVocabSaveState _saveState;
  late bool _isKnown;

  @override
  void initState() {
    super.initState();
    _isKnown = widget.initiallyKnown;
    _saveState =
        widget.initialSaveState ??
        (widget.initiallySaved
            ? LookupVocabSaveState.sameContextSaved
            : LookupVocabSaveState.notSaved);
    if (widget.prefetchedSense != null &&
        widget.prefetchedSense!.trim().isNotEmpty) {
      _aiSense = widget.prefetchedSense!.trim();
    }
    _fetchContextSense();
  }

  @override
  void dispose() {
    _request?.cancel();
    super.dispose();
  }

  Future<void> _openConsent() async {
    await SettingsPrivacySheet.showForReading(context);
    if (mounted && ref.read(aiClientProvider).aliyunAllowed) {
      await _fetchContextSense();
    }
  }

  Future<void> _fetchContextSense() async {
    final ai = ref.read(aiClientProvider);
    _request?.cancel();
    final request = _request = AiCancellation();
    // The gateway can return a local, previously completed result even
    // after the user has turned off the network.
    setState(() {
      _canReviewConsent = false;
      _isLoadingAi = _aiSense == null;
      _aiError = null;
      _canRetryAi = false;
    });
    try {
      final res = await ai.sense(
        cancellation: request,
        word: widget.contextInfo.surface,
        sentence: widget.contextInfo.sentence,
      );
      if (mounted && !request.isCancelled) {
        setState(() {
          _aiSense = res.pos.isNotEmpty
              ? '${res.pos} ${res.senseZh}'
              : res.senseZh;
          _aiNote = res.note;
          _aiError = null;
          _canRetryAi = false;
          _isLoadingAi = false;
        });
      }
    } on LingferError catch (err) {
      if (mounted && !request.isCancelled) {
        setState(() {
          if (_aiSense == null) {
            _aiError = err.userMessage;
            _canReviewConsent =
                err.kind == LingferErrorKind.unconfiguredAi &&
                ai.canEnableAliyun &&
                !ai.aliyunAllowed;
            _canRetryAi = err.kind.isRecoverableAiError;
          }
          _isLoadingAi = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() {
          if (_aiSense == null) {
            _aiError = LingferStrings.contextSenseUnavailable;
            _canRetryAi = true;
          }
          _isLoadingAi = false;
        });
      }
    }
  }

  Future<void> _handleSaveVocab() async {
    if (_saveState == LookupVocabSaveState.sameContextSaved) return;
    final allowAdditional = _saveState == LookupVocabSaveState.canAddContext;
    final senseSrc = (_aiSense != null && _aiSense!.trim().isNotEmpty)
        ? VocabSenseSource.ai
        : VocabSenseSource.dictionary;
    final lexicon = ref.read(lexiconDataSourceProvider).asData?.value;
    final svc = ref.read(vocabServiceProvider);
    final outcome = await svc.saveWordToVocabChecked(
      lemma: widget.contextInfo.lemma,
      surface: widget.contextInfo.surface,
      sentence: widget.contextInfo.sentence,
      bookId: widget.bookId,
      paragraphId: widget.contextInfo.paragraphId,
      dictSense: widget.contextInfo.entry?.fullZh ?? '',
      contextSense: _aiSense,
      senseSource: senseSrc,
      lexicon: lexicon,
      nativeSuspectFlag: widget.contextInfo.suspectMerged,
      allowAdditionalContext: allowAdditional,
    );
    if (outcome == VocabSaveOutcome.suspectMerged) {
      if (!mounted) return;
      final confirmed = await showLingferPlatformAlertDialog(
        context: context,
        title: LingferStrings.suspectMergedTitle,
        message: LingferStrings.suspectMergedSaveConfirm(
          widget.contextInfo.surface,
        ),
        cancelLabel: LingferStrings.cancel,
        confirmLabel: LingferStrings.stillSaveWord,
      );
      if (confirmed != true || !mounted) return;
      await svc.saveWordToVocabChecked(
        lemma: widget.contextInfo.lemma,
        surface: widget.contextInfo.surface,
        sentence: widget.contextInfo.sentence,
        bookId: widget.bookId,
        paragraphId: widget.contextInfo.paragraphId,
        dictSense: widget.contextInfo.entry?.fullZh ?? '',
        contextSense: _aiSense,
        senseSource: senseSrc,
        forceSave: true,
        allowAdditionalContext: allowAdditional,
      );
    }
    if (!mounted) return;
    HapticFeedback.lightImpact();
    widget.onVocabSaved?.call();
    setState(() {
      _saveState = LookupVocabSaveState.sameContextSaved;
      _isKnown = false;
    });
    if (widget.closeOnSave) {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _handleMarkKnown() async {
    await ref
        .read(vocabDaoProvider)
        .markWordKnown(
          widget.contextInfo.lemma,
          DateTime.now(),
          source: VocabStateSource.manual,
          surface: widget.contextInfo.surface,
          bookId: widget.bookId,
        );
    widget.onMarkedKnown();
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _handleUndoKnown() async {
    await ref
        .read(vocabServiceProvider)
        .undoMarkWordKnown(widget.contextInfo.lemma);
    HapticFeedback.selectionClick();
    widget.onUndidKnown?.call();
    if (!mounted) return;
    setState(() => _isKnown = false);
    if (widget.closeOnSave) {
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final readerFontSize = ref.watch(
      readingPrefsProvider.select((p) => p.readerFontSize),
    );
    final typography = ReaderTypographyScale.fromFontSize(readerFontSize);

    return WordLookupSheet(
      contextInfo: widget.contextInfo,
      isAlreadySaved: _saveState == LookupVocabSaveState.sameContextSaved,
      isKnownWord: _isKnown,
      isMasteredVocab: widget.initiallyMasteredVocab && _isKnown,
      canAddAdditionalContext: _saveState == LookupVocabSaveState.canAddContext,
      archiveReasonText: widget.archiveReasonText,
      readingMode: widget.readingMode,
      typography: typography,
      onFontSizeChanged: (nextSize) =>
          ref.read(readingPrefsProvider.notifier).setReaderFontSize(nextSize),
      onTranslateParagraph: widget.onTranslateParagraph,
      aiContextSense: _aiSense,
      aiContextNote: _aiNote,
      isAiLoading: _isLoadingAi,
      aiErrorText: _aiError,
      aiActionLabel: _canReviewConsent ? '联网说明' : LingferStrings.retry,
      onRetryAi: _canReviewConsent
          ? _openConsent
          : _canRetryAi
          ? _fetchContextSense
          : null,
      initiallyExpandStudyContext: true,
      firstEncounterBookTitle: widget.firstEncounterBookTitle,
      firstEncounterSentence: widget.firstEncounterSentence,
      onMarkKnown: _handleMarkKnown,
      onUndoKnown: _handleUndoKnown,
      onSaveVocab: _handleSaveVocab,
    );
  }
}
