import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../core/ai/ai_client.dart';
import '../../../core/db/providers.dart';
import '../../../core/db/tables.dart';
import '../../../core/errors/app_error.dart';
import '../../lexicon/data/lexicon_repository.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../../settings/data/reading_prefs.dart';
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
  final LookupVocabSaveState? initialSaveState;
  final bool closeOnSave;
  final VoidCallback onMarkedKnown;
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
  late LookupVocabSaveState _saveState;

  @override
  void initState() {
    super.initState();
    _saveState = widget.initialSaveState ??
        (widget.initiallySaved
            ? LookupVocabSaveState.sameContextSaved
            : LookupVocabSaveState.notSaved);
    if (widget.prefetchedSense != null &&
        widget.prefetchedSense!.trim().isNotEmpty) {
      _aiSense = widget.prefetchedSense!.trim();
    }
    _fetchContextSense();
  }

  Future<void> _fetchContextSense() async {
    final ai = ref.read(aiClientProvider);
    if (widget.contextInfo.sentence.trim().isEmpty ||
        !(await ai.hasActiveEndpoint())) {
      return;
    }
    if (!mounted) return;
    setState(() {
      _isLoadingAi = _aiSense == null;
      _aiError = null;
    });
    try {
      final res = await ai.sense(
        word: widget.contextInfo.surface,
        sentence: widget.contextInfo.sentence,
      );
      if (mounted) {
        setState(() {
          _aiSense = res.pos.isNotEmpty
              ? '${res.pos} ${res.senseZh}'
              : res.senseZh;
          _aiNote = res.note;
          _isLoadingAi = false;
        });
      }
    } on LingferError catch (err) {
      if (mounted) {
        setState(() {
          if (_aiSense == null) {
            _aiError = err.userMessage;
          }
          _isLoadingAi = false;
        });
      }
    } catch (_) {
      if (mounted) {
        setState(() => _isLoadingAi = false);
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
      final confirmed = await showCupertinoDialog<bool>(
        context: context,
        builder: (ctx) => CupertinoAlertDialog(
          title: const Text(LingferStrings.suspectMergedTitle),
          content: Text(
            LingferStrings.suspectMergedSaveConfirm(widget.contextInfo.surface),
          ),
          actions: <Widget>[
            CupertinoDialogAction(
              onPressed: () => Navigator.of(ctx).pop(false),
              child: const Text(LingferStrings.cancel),
            ),
            CupertinoDialogAction(
              isDefaultAction: true,
              onPressed: () => Navigator.of(ctx).pop(true),
              child: const Text(LingferStrings.stillSaveWord),
            ),
          ],
        ),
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
    setState(() => _saveState = LookupVocabSaveState.sameContextSaved);
    if (widget.closeOnSave) {
      Navigator.of(context).maybePop();
    }
  }

  Future<void> _handleMarkKnown() async {
    await ref
        .read(vocabDaoProvider)
        .markWordKnown(widget.contextInfo.lemma, DateTime.now());
    widget.onMarkedKnown();
    if (mounted) {
      Navigator.of(context).pop();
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
      canAddAdditionalContext:
          _saveState == LookupVocabSaveState.canAddContext,
      readingMode: widget.readingMode,
      typography: typography,
      onFontSizeChanged: (nextSize) => ref
          .read(readingPrefsProvider.notifier)
          .setReaderFontSize(nextSize),
      onTranslateParagraph: widget.onTranslateParagraph,
      aiContextSense: _aiSense,
      aiContextNote: _aiNote,
      isAiLoading: _isLoadingAi,
      aiErrorText: _aiError,
      firstEncounterBookTitle: widget.firstEncounterBookTitle,
      firstEncounterSentence: widget.firstEncounterSentence,
      onMarkKnown: _handleMarkKnown,
      onSaveVocab: _handleSaveVocab,
    );
  }
}
