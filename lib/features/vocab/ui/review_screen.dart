import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/providers.dart';
import '../../../core/db/vocab_dao.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/vocab_service.dart';
import '../domain/sm2.dart';

/// Full-screen SM-2 cloze flashcard review session (`T3.4`).
class ReviewScreen extends ConsumerStatefulWidget {
  const ReviewScreen({super.key});

  @override
  ConsumerState<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends ConsumerState<ReviewScreen> {
  List<VocabWithSource> _queue = <VocabWithSource>[];
  int _currentIndex = 0;
  int _rememberedCount = 0;
  bool _isFlipped = false;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _loadDueBatch());
  }

  Future<void> _loadDueBatch() async {
    final items = await ref.read(vocabDaoProvider).getDueReviews(
          asOf: DateTime.now(),
          limit: 20,
        );
    if (!mounted) {
      return;
    }
    setState(() {
      _queue = items;
      _isLoading = false;
    });
  }

  Future<void> _gradeCurrent(int grade) async {
    if (_currentIndex >= _queue.length) {
      return;
    }
    final current = _queue[_currentIndex];
    await ref.read(vocabServiceProvider).submitReviewGrade(
          item: current,
          grade: grade,
        );
    if (!mounted) {
      return;
    }
    setState(() {
      if (grade >= 3) {
        _rememberedCount++;
      }
      _currentIndex++;
      _isFlipped = false;
    });
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final isDone = !_isLoading && _currentIndex >= _queue.length;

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
        title: Text(
          _queue.isEmpty || isDone
              ? LingferStrings.startReview
              : '${_currentIndex + 1} / ${_queue.length}',
          style: TextStyle(
            color: palette.ink,
            fontSize: LingferTokens.fontSizeCardTitle,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(LingferTokens.space24),
          child: _isLoading
              ? const Center(child: CupertinoActivityIndicator())
              : isDone
                  ? _ReviewSummaryView(
                      total: _queue.length,
                      remembered: _rememberedCount,
                      onDone: () => context.pop(),
                    )
                  : _ReviewCardView(
                      item: _queue[_currentIndex],
                      isFlipped: _isFlipped,
                      onFlip: () => setState(() => _isFlipped = !_isFlipped),
                      onGrade: _gradeCurrent,
                    ),
        ),
      ),
    );
  }
}

class _ReviewCardView extends StatelessWidget {
  const _ReviewCardView({
    required this.item,
    required this.isFlipped,
    required this.onFlip,
    required this.onGrade,
  });

  final VocabWithSource item;
  final bool isFlipped;
  final VoidCallback onFlip;
  final ValueChanged<int> onGrade;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final entry = item.entry;
    final cloze = buildClozeSentence(
      sentence: entry.sentence,
      surface: entry.surface,
      lemma: entry.lemma,
    );

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Expanded(
          child: LingferSurfaceCard(
            onTap: onFlip,
            padding: const EdgeInsets.all(LingferTokens.space24),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: <Widget>[
                Text(
                  isFlipped ? entry.sentence : cloze,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontFamily: LingferTokens.bodySerifFamily,
                    color: palette.ink,
                    fontSize: LingferTokens.fontSizePageTitle,
                    height: 1.6,
                  ),
                ),
                const SizedBox(height: LingferTokens.space24),
                if (!isFlipped)
                  Text(
                    LingferStrings.tapCardToFlip,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: palette.inkSecondary,
                      fontSize: LingferTokens.fontSizeCaption,
                    ),
                  )
                else ...<Widget>[
                  Container(height: 1, color: palette.divider),
                  const SizedBox(height: LingferTokens.space16),
                  Text(
                    entry.lemma,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontFamily: LingferTokens.bodySerifFamily,
                      color: palette.brand,
                      fontSize: LingferTokens.fontSizePageTitle,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: LingferTokens.space8),
                  Text(
                    entry.contextSense.trim().isNotEmpty
                        ? '${entry.contextSense}\n${entry.dictSense}'
                        : entry.dictSense,
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: palette.ink,
                      fontSize: LingferTokens.fontSizeBody,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: LingferTokens.space12),
                  Text(
                    '《${item.bookTitle}》',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      color: palette.inkSecondary,
                      fontSize: LingferTokens.fontSizeCaption,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
        const SizedBox(height: LingferTokens.space16),
        Row(
          children: <Widget>[
            Expanded(
              child: LingferSecondaryButton(
                label: LingferStrings.gradeAgain,
                isDestructive: true,
                onPressed: () => onGrade(1),
              ),
            ),
            const SizedBox(width: LingferTokens.space8),
            Expanded(
              child: LingferSecondaryButton(
                label: LingferStrings.gradeHard,
                onPressed: () => onGrade(3),
              ),
            ),
            const SizedBox(width: LingferTokens.space8),
            Expanded(
              child: LingferSecondaryButton(
                label: LingferStrings.gradeGood,
                onPressed: () => onGrade(4),
              ),
            ),
            const SizedBox(width: LingferTokens.space8),
            Expanded(
              child: LingferPrimaryButton(
                label: LingferStrings.gradeEasy,
                onPressed: () => onGrade(5),
              ),
            ),
          ],
        ),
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
