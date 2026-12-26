import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../core/ai/ai_client.dart';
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
    this.lookupMemory,
    this.memoryUnavailable = false,
    this.historySaved = true,
    this.onKnownCommitted,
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
  final LookupMemory? lookupMemory;
  final bool memoryUnavailable, historySaved;
  final ValueChanged<LookupMemory>? onKnownCommitted;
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
  LookupMemory? _memory;
  bool _busy = false;
  bool _missing = false;
  late final VocabService _owner;
  bool get _active =>
      mounted &&
      identical(_owner.vocabDao, ref.read(vocabServiceProvider).vocabDao);
  String? _message;

  @override
  void initState() {
    super.initState();
    _owner = ref.read(vocabServiceProvider);
    _memory = widget.lookupMemory;
    _missing = widget.memoryUnavailable;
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
    if (_active && ref.read(aiClientProvider).aliyunAllowed) {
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
      if (_active && !request.isCancelled) {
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
      if (_active && !request.isCancelled) {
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
      if (_active && !request.isCancelled) {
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

  void _accept(LookupMemory memory, {String? message}) {
    setState(() {
      _memory = memory;
      _missing = false;
      _message = message;
      _saveState = VocabService.evaluateLookupSaveState(
        existing: memory.stored,
        bookId: widget.bookId,
        paragraphId: widget.contextInfo.paragraphId,
        sentence: widget.contextInfo.sentence,
      );
      _isKnown = memory.isKnown;
    });
  }

  Future<void> _reload({String? message}) async {
    try {
      final memory = await _owner.lookupMemory(widget.contextInfo.lemma);
      if (_active) _accept(memory, message: message);
    } catch (_) {
      if (mounted) setState(() => _missing = true);
    }
  }

  Future<void> _act(Future<void> Function() action) async {
    if (_busy || !_active) return;
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await action();
    } on ReviewSnapshotChanged {
      if (mounted) await _reload(message: LingferLookupStrings.changed);
    } catch (_) {
      if (mounted) setState(() => _message = LingferLookupStrings.writeFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _closeIfCurrent({bool force = false}) {
    if (mounted &&
        (force || widget.closeOnSave) &&
        ModalRoute.of(context)?.isCurrent == true) {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _handleSaveVocab() async {
    if (_saveState == LookupVocabSaveState.sameContextSaved || _missing) return;
    final ctx = widget.contextInfo;
    final lexicon = ref.read(lexiconDataSourceProvider).asData?.value;
    final suspect = VocabService.isSuspectMergedWord(
      surface: ctx.surface,
      lemma: ctx.lemma,
      lexicon: lexicon,
      nativeSuspectFlag: ctx.suspectMerged,
    );
    if (suspect) {
      final confirmed = await showLingferPlatformAlertDialog(
        context: context,
        title: LingferStrings.suspectMergedTitle,
        message: LingferStrings.suspectMergedSaveConfirm(ctx.surface),
        cancelLabel: LingferStrings.cancel,
        confirmLabel: LingferStrings.stillSaveWord,
      );
      if (confirmed != true ||
          !mounted ||
          !_active ||
          ModalRoute.of(context)?.isCurrent != true) {
        return;
      }
    }
    final svc = _owner;
    final saved = await svc.writeLookup(
      lemma: ctx.lemma,
      expected: _memory,
      write: () => svc.saveWordToVocabChecked(
        lemma: ctx.lemma,
        surface: ctx.surface,
        sentence: ctx.sentence,
        bookId: widget.bookId,
        paragraphId: ctx.paragraphId,
        dictSense: ctx.entry?.fullZh ?? '',
        contextSense: _aiSense,
        forceSave: suspect,
        lexicon: lexicon,
        allowAdditionalContext:
            _saveState == LookupVocabSaveState.canAddContext,
      ),
    );
    if (!_active) return;
    _accept(saved.after);
    if (saved.result == VocabSaveOutcome.duplicate &&
        _saveState != LookupVocabSaveState.sameContextSaved) {
      setState(() => _message = LingferLookupStrings.changed);
      return;
    }
    HapticFeedback.lightImpact();
    widget.onVocabSaved?.call();
    _closeIfCurrent();
  }

  Future<void> _known(bool mark) async {
    if (_missing) return;
    final service = _owner;
    final ctx = widget.contextInfo;
    final committed = await service.writeLookup(
      lemma: ctx.lemma,
      expected: _memory,
      write: () => mark
          ? service.vocabDao.markWordKnown(
              ctx.lemma,
              DateTime.now(),
              source: VocabStateSource.manual,
              surface: ctx.surface,
              bookId: widget.bookId,
            )
          : service.undoMarkWordKnown(ctx.lemma),
    );
    if (!_active) return;
    _accept(committed.after);
    HapticFeedback.selectionClick();
    if (mark) {
      widget.onKnownCommitted?.call(committed.after);
      widget.onMarkedKnown();
    } else {
      widget.onUndidKnown?.call();
    }
    _closeIfCurrent(force: mark);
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
      isMasteredVocab:
          (_memory?.stored?.isMastered ?? widget.initiallyMasteredVocab) &&
          _isKnown,
      canAddAdditionalContext: _saveState == LookupVocabSaveState.canAddContext,
      archiveReasonText: identical(_memory, widget.lookupMemory)
          ? widget.archiveReasonText
          : null,
      readingMode: widget.readingMode,
      typography: typography,
      onFontSizeChanged: (nextSize) =>
          ref.read(readingPrefsProvider.notifier).setReaderFontSize(nextSize),
      onTranslateParagraph: widget.onTranslateParagraph,
      aiContextSense: _aiSense,
      aiContextNote: _aiNote,
      isAiLoading: _isLoadingAi,
      aiErrorText: _aiError,
      aiActionLabel: _canReviewConsent
          ? LingferLookupStrings.consent
          : LingferStrings.retry,
      onRetryAi: _canReviewConsent
          ? _openConsent
          : _canRetryAi
          ? _fetchContextSense
          : null,
      initiallyExpandStudyContext: true,
      firstEncounterBookTitle: _saveState == LookupVocabSaveState.canAddContext
          ? (_memory?.stored?.displaySourceTitle ??
                widget.firstEncounterBookTitle)
          : null,
      firstEncounterSentence:
          _memory?.stored?.entry.sentence ?? widget.firstEncounterSentence,
      onMarkKnown: () => _act(() => _known(true)),
      onUndoKnown: () => _act(() => _known(false)),
      onSaveVocab: () => _act(_handleSaveVocab),
      saving: _busy,
      storageMessage: _missing
          ? LingferLookupStrings.readFailed
          : _message ??
                (widget.historySaved
                    ? null
                    : LingferLookupStrings.historyFailed),
      onReload: _missing ? () => _act(_reload) : null,
    );
  }
}
