import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../domain/review_question.dart';
import '../domain/review_quiz_engine.dart';
import 'vocab_source_and_edit_sheets.dart';

class ReviewAnswer extends StatelessWidget {
  const ReviewAnswer({
    required this.question,
    required this.lexEntry,
    required this.feedback,
    required this.onJump,
    required this.headingKey,
    super.key,
  });
  final ReviewQuestion question;
  final LexiconEntry? lexEntry;
  final QuizFeedback? feedback;
  final VoidCallback? onJump;
  final GlobalKey headingKey;

  Widget _heading(LingferPalette palette, String phonetic, bool hasSense) =>
      Semantics(
        key: headingKey,
        liveRegion: true,
        label: feedback == null
            ? null
            : LingferVocabStrings.answerIs(feedback!.answer),
        child: Wrap(
          spacing: LingferTokens.space8,
          runSpacing: LingferTokens.space4,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [
            Text(
              question.surface,
              key: const Key('review_revealed_surface_word'),
              style: TextStyle(
                fontFamily: LingferTokens.bodySerifFamily,
                fontFamilyFallback: LingferTokens.mixedTextFallback,
                color: palette.brand,
                fontSize: LingferTokens.fontSizeCardTitle + 1,
                fontWeight: FontWeight.w600,
              ),
            ),
            if (question.surface.toLowerCase() != question.lemma.toLowerCase())
              Text(
                '（${question.lemma}）',
                style: TextStyle(
                  color: palette.inkSecondary,
                  fontSize: LingferTokens.fontSizeCaption,
                ),
              ),
            if (phonetic.isNotEmpty)
              Text(
                '/$phonetic/',
                style: TextStyle(
                  color: palette.inkSecondary,
                  fontSize: LingferTokens.fontSizeCaption,
                ),
              ),
            if (hasSense) VocabSenseSourcePill(senseSource: question.origin),
            if (feedback?.picked case final option?)
              Text(
                option.isCorrect
                    ? LingferVocabStrings.didRemember
                    : LingferVocabStrings.youSelected(option.text),
                style: TextStyle(
                  color: option.isCorrect ? palette.success : palette.danger,
                  fontSize: LingferTokens.fontSizeCaption,
                  fontWeight: FontWeight.w600,
                ),
              ),
          ],
        ),
      );

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final phonetic = lexEntry?.phonetic ?? '';
    final saved = question.entry.dictSense.trim();
    final dictionary = saved.isEmpty ? (lexEntry?.fullZh.trim() ?? '') : saved;
    final senses = {question.sense, dictionary}..remove('');
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _heading(palette, phonetic, senses.isNotEmpty),
        const SizedBox(height: LingferTokens.space8),
        if (question.needsContext)
          Text(
            LingferVocabStrings.reviewNoContext,
            style: TextStyle(
              color: palette.inkSecondary,
              fontSize: LingferTokens.fontSizeCaption,
            ),
          ),
        if (question.sense.isNotEmpty || senses.isEmpty)
          Text(
            senses.isEmpty
                ? LingferStrings.wordNotInDictionary
                : question.sense,
            style: TextStyle(
              color: palette.ink,
              fontSize: LingferTokens.fontSizeBody,
              height: 1.45,
            ),
          ),
        if (dictionary.isNotEmpty && question.sense != dictionary)
          Text(
            question.sense.isEmpty && !question.needsContext
                ? dictionary
                : LingferVocabStrings.dictionaryReference(dictionary),
            style: TextStyle(
              color: question.sense.isEmpty
                  ? palette.ink
                  : palette.inkSecondary,
              fontSize: question.sense.isEmpty
                  ? LingferTokens.fontSizeBody
                  : LingferTokens.fontSizeCaption,
              height: 1.45,
            ),
          ),
        if (question.hasSource)
          _ReviewSourceLink(question: question, onJump: onJump),
        if (question.otherExamples.isNotEmpty) ...[
          const SizedBox(height: LingferTokens.space8),
          Text(
            LingferStrings.reviewOtherContextsLabel,
            style: TextStyle(
              color: palette.inkSecondary,
              fontSize: LingferTokens.fontSizeCaption,
              fontWeight: FontWeight.w600,
            ),
          ),
          for (final other in question.otherExamples.take(2))
            Padding(
              padding: const EdgeInsets.only(top: LingferTokens.space4),
              child: Text(
                other.contextSense.trim().isEmpty
                    ? '• ${other.sentence}'
                    : '• ${other.sentence}（${other.contextSense.trim()}）',
                style: TextStyle(
                  fontFamily: LingferTokens.bodySerifFamily,
                  fontFamilyFallback: LingferTokens.mixedTextFallback,
                  color: palette.inkSecondary,
                  fontSize: LingferTokens.fontSizeCaption,
                  height: 1.45,
                ),
              ),
            ),
        ],
      ],
    );
  }
}

class _ReviewSourceLink extends StatelessWidget {
  const _ReviewSourceLink({required this.question, required this.onJump});
  final ReviewQuestion question;
  final VoidCallback? onJump;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final action = question.available
        ? LingferStrings.jumpToSource
        : LingferVocabStrings.recover;
    final title = question.title.trim();
    final hasTitle =
        title.isNotEmpty && title != LingferStrings.deletedBookPlaceholder;
    return Align(
      alignment: Alignment.centerLeft,
      child: CupertinoButton(
        key: const Key('review_revealed_source_jump'),
        padding: EdgeInsets.zero,
        onPressed: onJump,
        child: ConstrainedBox(
          constraints: const BoxConstraints(minHeight: 48),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(CupertinoIcons.book, size: 16, color: palette.brand),
              const SizedBox(width: LingferTokens.space8),
              Flexible(
                child: Text(
                  hasTitle
                      ? '$action · ${LingferStrings.reviewFromBook(title)}'
                      : action,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.brand,
                    fontSize: LingferTokens.fontSizeCaption,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: LingferTokens.space4),
              Icon(
                CupertinoIcons.chevron_right,
                size: 14,
                color: palette.brand,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
