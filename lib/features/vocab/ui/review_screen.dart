import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/providers.dart';
import '../../../shared/widgets/widgets.dart';
import '../../lexicon/data/lexicon_repository.dart';
import '../data/review_round.dart';
import '../data/vocab_service.dart';
import '../domain/review_question.dart';
import '../domain/review_quiz_engine.dart';
import '../domain/review_timing.dart';
import 'review_card_widgets.dart';
import 'review_controls.dart';
import 'review_progress.dart';
import 'vocab_source_and_edit_sheets.dart';

/// A different account or source starts an independent set of questions.
class ReviewScreen extends ConsumerWidget {
  const ReviewScreen({this.sourceFilterKey, this.sourceFilterTitle, super.key});
  final String? sourceFilterKey;
  final String? sourceFilterTitle;

  @override
  Widget build(BuildContext context, WidgetRef ref) => _ReviewView(
    key: ValueKey((ref.watch(vocabDaoProvider), sourceFilterKey)),
    source: sourceFilterKey,
    title: sourceFilterTitle,
  );
}

class _ReviewView extends ConsumerStatefulWidget {
  const _ReviewView({required this.source, required this.title, super.key});
  final String? source, title;

  @override
  ConsumerState<_ReviewView> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends ConsumerState<_ReviewView> {
  ReviewRound? _round;
  List<QuizChoice> _choices = const [];
  final _answerKey = GlobalKey();
  int? _selected;
  bool _shown = false;
  bool _busy = false;
  bool _loadFailed = false;
  int _seed = 0;

  bool get _correct => _selected != null && _choices[_selected!].isCorrect;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    if (_busy) return;
    _busy = true;
    if (_loadFailed) setState(() => _loadFailed = false);
    try {
      final batch = await ReviewRound.load(
        ref.read(vocabServiceProvider),
        source: widget.source,
      );
      if (!mounted) return;
      setState(() {
        _round = batch;
        _prepare();
      });
    } catch (_) {
      if (mounted) setState(() => _loadFailed = true);
    } finally {
      _busy = false;
    }
  }

  void _prepare() {
    _shown = false;
    _selected = null;
    final round = _round!;
    if (round.isFinished) return;
    final lexicon =
        ref.read(lexiconDataSourceProvider).asData?.value ??
        InMemoryLexiconDataSource();
    final question = round.current;
    _choices = question.choices(
      lexicon,
      question.entry.id.hashCode ^ (++_seed * 7919),
    );
  }

  bool _current(ReviewQuestion question) =>
      mounted &&
      _round?.isFinished == false &&
      identical(question, _round!.current) &&
      ModalRoute.of(context)?.isCurrent != false;

  void _reveal(ReviewQuestion question, [int? index]) {
    if (!_current(question) || _shown || _busy) return;
    if (index != null) HapticFeedback.selectionClick();
    setState(() {
      _shown = true;
      _selected = index;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!_current(question) || !_shown) return;
      final anchor = _answerKey.currentContext;
      if (anchor == null) return;
      final box = anchor.findRenderObject();
      final viewport = Scrollable.maybeOf(anchor)?.context.findRenderObject();
      if (box is RenderBox && viewport is RenderBox) {
        final top = box.localToGlobal(Offset.zero, ancestor: viewport).dy;
        // Keep an already visible example stationary. Bring the gloss back
        // into view from either side after the user scrolls to a later option.
        final roomForGloss = MediaQuery.textScalerOf(anchor).scale(32);
        if (top >= 0 &&
            top + box.size.height + roomForGloss <= viewport.size.height) {
          return;
        }
      }
      Scrollable.ensureVisible(anchor, alignment: 0.1);
    });
  }

  Future<void> _apply(
    ReviewQuestion question, {
    bool? correct,
    bool mastered = false,
  }) async {
    if (!_current(question) || !_shown || _busy) return;
    setState(() => _busy = true);
    final round = _round!;
    try {
      if (correct == null) {
        await navigateToVerifiedVocabSource(
          context: context,
          ref: ref,
          entry: question.entry,
          targetContext: question.example,
          fallbackTitle: question.title,
        );
        if (!_current(question)) return;
      }
      final result = correct == null
          ? await round.refresh()
          : await round.answer(correct: correct, mastered: mastered);
      if (!mounted) return;
      if (result == ReviewResult.refreshed) {
        _message(LingferVocabStrings.reviewChanged);
      }
      if (result == ReviewResult.removed) {
        _message(LingferVocabStrings.reviewRemoved);
      }
      if (result != ReviewResult.unchanged && result != ReviewResult.busy) {
        setState(_prepare);
      }
    } catch (_) {
      if (mounted) {
        _message(
          correct == null
              ? LingferVocabStrings.sourceFailed
              : LingferVocabStrings.reviewFailed,
        );
      }
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _message(String label) {
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(label)));
  }

  void _close() {
    final router = GoRouter.maybeOf(context);
    if (router != null && router.canPop()) {
      router.pop();
    } else {
      Navigator.of(context).maybePop();
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final round = _round;
    final compact =
        MediaQuery.sizeOf(context).width <
            LingferTokens.compactOuterWidthBreakpoint ||
        MediaQuery.sizeOf(context).height < 520;
    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.surface,
        foregroundColor: palette.ink,
        elevation: 0,
        titleSpacing: LingferTokens.space8,
        leading: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: _close,
          child: Icon(
            CupertinoIcons.xmark,
            color: palette.ink,
            semanticLabel: LingferStrings.close,
          ),
        ),
        title: ReviewProgress(round: round, title: widget.title),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: LingferTokens.tabletPageMaxWidth,
            ),
            child: Padding(
              padding: EdgeInsets.all(
                compact ? LingferTokens.space12 : LingferTokens.space24,
              ),
              child: _loadFailed
                  ? Center(
                      child: LingferSecondaryButton(
                        label: LingferVocabStrings.reviewReadError,
                        onPressed: _load,
                      ),
                    )
                  : round == null
                  ? const Center(child: CupertinoActivityIndicator())
                  : round.isFinished
                  ? ReviewSummaryView(
                      total: round.totalUnique,
                      remembered: round.firstAttemptRememberedCount,
                      fromSource: round.sourceKey != null,
                      onDone: _close,
                    )
                  : _quiz(context, round),
            ),
          ),
        ),
      ),
    );
  }

  Widget _quiz(BuildContext context, ReviewRound round) {
    final question = round.current;
    final palette = LingferAppTheme.paletteOf(context);
    final lexEntry = ref
        .watch(lexiconDataSourceProvider)
        .asData
        ?.value
        .lookup(question.lemma);
    final selfGrade = _choices.isEmpty;
    final hint = selfGrade
        ? (question.needsContext
              ? LingferVocabStrings.reviewNoContext
              : LingferVocabStrings.reviewSelfPrompt)
        : question.gap == null
        ? LingferVocabStrings.reviewWordChoice
        : LingferStrings.reviewChoosePrompt;

    return ReviewLayout(
      key: ValueKey(_seed),
      prompt: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          ReviewPromptCard(
            question: question,
            lexEntry: lexEntry,
            isRevealed: _shown,
            feedback: _shown && !selfGrade
                ? (
                    answer: _choices.firstWhere((c) => c.isCorrect).text,
                    picked: _selected == null ? null : _choices[_selected!],
                  )
                : null,
            answerKey: _answerKey,
            onJumpToSource: _busy ? null : () => _apply(question),
          ),
          if (!_shown || !selfGrade) ...[
            const SizedBox(height: LingferTokens.space16),
            if (!_shown) ...[
              Text(
                hint,
                style: TextStyle(
                  color: palette.inkSecondary,
                  fontSize: LingferTokens.fontSizeCaption,
                ),
              ),
              const SizedBox(height: LingferTokens.space12),
            ],
            for (var i = 0; i < _choices.length; i++) ...[
              ReviewChoiceTile(
                choice: _choices[i],
                isRevealed: _shown,
                isSelected: _selected == i,
                onTap: _shown ? null : () => _reveal(question, i),
              ),
              const SizedBox(height: LingferTokens.space8),
            ],
          ],
        ],
      ),
      controls: ReviewControls(
        revealed: _shown,
        selfGrade: selfGrade,
        correct: _correct,
        retry: round.isCurrentRequeued,
        busy: _busy,
        onlyQuestion: round.pendingCount == 1,
        timing: ReviewTiming.compute(
          question.item.reviewState,
          grade: _correct ? 4 : 1,
          now: DateTime.now(),
        ),
        onShow: () => _reveal(question),
        onGrade: (correct, mastered) =>
            _apply(question, correct: correct, mastered: mastered),
      ),
    );
  }
}
