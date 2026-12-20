import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';
import '../../../core/db/vocab_dao.dart';
import '../../../shared/widgets/widgets.dart';
import '../../lexicon/data/lexicon_repository.dart';
import '../data/vocab_service.dart';
import '../domain/review_quiz_engine.dart';
import '../domain/sm2.dart';
import 'review_card_widgets.dart';
import 'vocab_source_and_edit_sheets.dart';

/// Full-screen contextual cloze + 4-choice review supporting both `今天待复习`
/// and `按来源` review entries, first-attempt-only SM-2 scoring, and verified
/// source jump without re-scoring (`A4` & `L1.3`–`L1.4`).
class ReviewScreen extends ConsumerStatefulWidget {
  const ReviewScreen({
    this.sourceFilterKey,
    this.sourceFilterTitle,
    super.key,
  });

  final String? sourceFilterKey;
  final String? sourceFilterTitle;

  @override
  ConsumerState<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends ConsumerState<ReviewScreen> {
  ReviewSessionQueue<VocabWithSource>? _sessionQueue;
  List<QuizChoice> _choices = const <QuizChoice>[];
  int? _selectedIndex;
  bool _skippedToReveal = false;
  bool _isLoading = true;
  int _roundSeed = 1;

  bool get _isRevealed => _selectedIndex != null || _skippedToReveal;

  bool get _answeredCorrectly =>
      _selectedIndex != null &&
      _selectedIndex! < _choices.length &&
      _choices[_selectedIndex!].isCorrect;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadReviewBatch());
  }

  Future<void> _loadReviewBatch() async {
    await ref.read(vocabServiceProvider).repairEmptySentences();
    final dao = ref.read(vocabDaoProvider);
    final srcKey = widget.sourceFilterKey;
    final items = (srcKey != null && srcKey.trim().isNotEmpty)
        ? await dao.getReviewsBySource(
            sourceKey: srcKey.trim(),
            asOf: DateTime.now(),
            limit: 30,
          )
        : await dao.getDueReviews(
            asOf: DateTime.now(),
            limit: 20,
          );
    if (!mounted) return;
    final queue = ReviewSessionQueue<VocabWithSource>(
      initialItems: items,
      idOf: (v) => v.entry.id,
    );
    setState(() {
      _sessionQueue = queue;
      _isLoading = false;
      _prepareCurrentChoices();
    });
  }

  VocabContext? _activeContextFor(VocabWithSource item) =>
      item.contextForSource(widget.sourceFilterKey);

  void _prepareCurrentChoices() {
    final queue = _sessionQueue;
    if (queue == null || queue.isFinished) {
      _choices = const <QuizChoice>[];
      return;
    }
    final lexicon = ref.read(lexiconDataSourceProvider).asData?.value ??
        InMemoryLexiconDataSource();
    final curItem = queue.current;
    final cur = curItem.entry;
    final activeCtx = _activeContextFor(curItem);
    final effectiveCtxSense =
        (activeCtx != null && activeCtx.contextSense.trim().isNotEmpty)
            ? activeCtx.contextSense
            : cur.contextSense;
    _choices = buildReviewQuizChoices(
      lemma: cur.lemma,
      contextSense: effectiveCtxSense,
      dictSense: cur.dictSense,
      lexicon: lexicon,
      randomSeed: cur.id.hashCode ^ (_roundSeed++ * 7919),
    );
    _selectedIndex = null;
    _skippedToReveal = false;
  }

  void _selectOption(int index) {
    if (_isRevealed) return;
    HapticFeedback.selectionClick();
    setState(() => _selectedIndex = index);
  }

  void _revealDirectly() {
    if (_isRevealed) return;
    setState(() => _skippedToReveal = true);
  }

  Future<void> _advanceAfterReveal({required bool markMastered}) async {
    final queue = _sessionQueue;
    if (queue == null || queue.isFinished) return;
    final item = queue.current;
    final outcome = queue.submitCurrentAnswer(
      isCorrect: _answeredCorrectly,
      markMastered: markMastered,
    );

    final svc = ref.read(vocabServiceProvider);
    if (outcome.shouldWriteSm2) {
      await svc.submitReviewGrade(
        item: item,
        grade: outcome.sm2Grade,
        forceMastered: markMastered,
      );
    } else if (markMastered) {
      await svc.markWordKnownOrMastered(item.entry.lemma);
    }

    if (!mounted) return;
    setState(_prepareCurrentChoices);
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final queue = _sessionQueue;
    final isDone = !_isLoading && (queue == null || queue.isFinished);

    final progressLabel = (queue == null || queue.totalUnique == 0 || isDone)
        ? (widget.sourceFilterTitle?.isNotEmpty == true
            ? widget.sourceFilterTitle!
            : LingferStrings.startReview)
        : '${(queue.completedUniqueCount + 1).clamp(1, queue.totalUnique)} / ${queue.totalUnique}';

    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.surface,
        foregroundColor: palette.ink,
        elevation: 0,
        leading: CupertinoButton(
          padding: EdgeInsets.zero,
          onPressed: () => context.pop(),
          child: Icon(CupertinoIcons.xmark, color: palette.ink),
        ),
        title: Row(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Flexible(
              child: Text(
                progressLabel,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: palette.ink,
                  fontSize: LingferTokens.fontSizeCardTitle,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            if (widget.sourceFilterTitle != null &&
                widget.sourceFilterTitle!.isNotEmpty &&
                !isDone) ...<Widget>[
              const SizedBox(width: LingferTokens.space8),
              LingferLevelBadge(label: widget.sourceFilterTitle!),
            ],
            if (queue != null && !isDone && queue.isCurrentRequeued) ...<Widget>[
              const SizedBox(width: LingferTokens.space8),
              const LingferLevelBadge(
                label: LingferStrings.reviewRequeueBadge,
                highlighted: true,
              ),
            ],
          ],
        ),
      ),
      body: SafeArea(
        child: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: LingferTokens.tabletPageMaxWidth,
            ),
            child: Padding(
              padding: const EdgeInsets.all(LingferTokens.space24),
              child: _isLoading
                  ? const Center(child: CupertinoActivityIndicator())
                  : isDone
                      ? _ReviewSummaryView(
                          total: queue?.totalUnique ?? 0,
                          remembered: queue?.firstAttemptRememberedCount ?? 0,
                          onDone: () => context.pop(),
                        )
                      : _buildActiveQuizBody(context, queue!.current),
            ),
          ),
        ),
      ),
    );
  }

  String _previewScheduleHint(
    VocabWithSource item, {
    required bool isRequeued,
  }) {
    if (!_answeredCorrectly || isRequeued) {
      return LingferStrings.nextReviewTomorrow;
    }
    final now = DateTime.now();
    final rs = item.reviewState;
    final cur = rs == null
        ? Sm2State.initial(now)
        : Sm2State(
            ease: rs.ease,
            intervalDays: rs.intervalDays,
            repetitions: rs.repetitions,
            dueAt: rs.dueAt,
            lastReviewedAt: rs.lastReviewedAt,
          );
    final next = Sm2State.next(state: cur, grade: 4, now: now);
    return next.intervalDays <= 1
        ? LingferStrings.nextReviewTomorrow
        : LingferStrings.nextReviewInDays(next.intervalDays);
  }

  Widget _buildActiveQuizBody(BuildContext context, VocabWithSource current) {
    final palette = LingferAppTheme.paletteOf(context);
    final lexicon = ref.watch(lexiconDataSourceProvider).asData?.value;
    final lexEntry = lexicon?.lookup(current.entry.lemma);
    final isRequeued = _sessionQueue?.isCurrentRequeued ?? false;
    final activeCtx = _activeContextFor(current);
    final sourceTitle = activeCtx != null
        ? current.titleForContext(activeCtx)
        : current.displaySourceTitle;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          child: SingleChildScrollView(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                ReviewPromptCard(
                  item: current,
                  activeContext: activeCtx,
                  lexEntry: lexEntry,
                  isRevealed: _isRevealed,
                  onJumpToSource: () => navigateToVerifiedVocabSource(
                    context: context,
                    ref: ref,
                    entry: current.entry,
                    targetContext: activeCtx,
                    fallbackTitle: sourceTitle,
                  ),
                ),
                const SizedBox(height: LingferTokens.space16),
                Text(
                  LingferStrings.reviewChoosePrompt,
                  style: TextStyle(
                    color: palette.inkSecondary,
                    fontSize: LingferTokens.fontSizeCaption,
                  ),
                ),
                const SizedBox(height: LingferTokens.space12),
                for (var i = 0; i < _choices.length; i++) ...<Widget>[
                  ReviewChoiceTile(
                    choice: _choices[i],
                    isRevealed: _isRevealed,
                    isSelected: _selectedIndex == i,
                    onTap: _isRevealed ? null : () => _selectOption(i),
                  ),
                  const SizedBox(height: LingferTokens.space8),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: LingferTokens.space12),
        if (!_isRevealed)
          LingferSecondaryButton(
            label: LingferStrings.reviewRevealDirectly,
            onPressed: _revealDirectly,
          )
        else ...<Widget>[
          Text(
            _previewScheduleHint(current, isRequeued: isRequeued),
            textAlign: TextAlign.center,
            style: TextStyle(
              color: palette.inkSecondary,
              fontSize: LingferTokens.fontSizeCaption,
            ),
          ),
          const SizedBox(height: LingferTokens.space8),
          if (_answeredCorrectly) ...<Widget>[
            LingferPrimaryButton(
              label: LingferStrings.reviewNextItem,
              onPressed: () => _advanceAfterReveal(markMastered: false),
            ),
            const SizedBox(height: LingferTokens.space8),
            LingferSecondaryButton(
              label: LingferStrings.reviewMarkMastered,
              onPressed: () => _advanceAfterReveal(markMastered: true),
            ),
          ] else
            LingferPrimaryButton(
              label: LingferStrings.reviewRetryLater,
              onPressed: () => _advanceAfterReveal(markMastered: false),
            ),
        ],
      ],
    );
  }
}

class _ReviewSummaryView extends StatelessWidget {
  const _ReviewSummaryView({
    required this.total,
    required this.remembered,
    required this.onDone,
  });

  final int total;
  final int remembered;
  final VoidCallback onDone;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return Center(
      child: LingferSurfaceCard(
        padding: const EdgeInsets.all(LingferTokens.space24),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Icon(
              CupertinoIcons.checkmark_seal_fill,
              color: palette.brand,
              size: LingferTokens.space32,
            ),
            const SizedBox(height: LingferTokens.space16),
            Text(
              LingferStrings.reviewCompleteTitle,
              style: TextStyle(
                color: palette.ink,
                fontSize: LingferTokens.fontSizePageTitle,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: LingferTokens.space8),
            Text(
              total == 0
                  ? LingferStrings.noReviewDue
                  : LingferStrings.reviewSummaryStats(total, remembered),
              textAlign: TextAlign.center,
              style: TextStyle(
                color: palette.inkSecondary,
                fontSize: LingferTokens.fontSizeBody,
              ),
            ),
            const SizedBox(height: LingferTokens.space24),
            LingferPrimaryButton(
              label: LingferStrings.backToVocab,
              onPressed: onDone,
            ),
          ],
        ),
      ),
    );
  }
}
