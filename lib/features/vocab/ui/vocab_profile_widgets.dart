import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../../../shared/widgets/widgets.dart';
import '../../lexicon/data/lexicon_repository.dart';
import '../../settings/data/reading_prefs.dart';
import '../data/vocab_service.dart';
import '../domain/vocab_profile_explainer.dart';

/// Calm editorial card rendering explainable local profile facts (`L2`):
/// provenance (`手动标为认识 / 复习满 21 天掌握 / 旧记录·来源未知`), prompt reason,
/// factual recent lookup days & review outcomes, and rule/revision stamp.
class VocabArchiveExplanationCard extends ConsumerWidget {
  const VocabArchiveExplanationCard({
    required this.profile,
    required this.isKnownOrMastered,
    required this.isLearningInVocab,
    required this.lemma,
    super.key,
  });

  final VocabProfile? profile;
  final bool isKnownOrMastered;
  final bool isLearningInVocab;
  final String lemma;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = LingferAppTheme.paletteOf(context);
    final prefs = ref.watch(readingPrefsProvider);
    final lexicon = ref.watch(lexiconDataSourceProvider).asData?.value;
    final wordLevel = lexicon?.lookup(lemma)?.level ?? 0;
    final explanation = explainWordProfileAndGloss(
      profile: profile,
      isKnownOrMastered: isKnownOrMastered,
      isLearningInVocab: isLearningInVocab,
      wordLevel: wordLevel,
      prefs: prefs,
    );

    return Container(
      key: const Key('vocab_archive_explanation_card'),
      padding: const EdgeInsets.all(LingferTokens.space12),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
        border: Border.all(color: palette.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              Text(
                LingferProfileStrings.localArchiveCardTitle,
                style: TextStyle(
                  color: palette.inkSecondary,
                  fontSize: LingferTokens.fontSizeCaption,
                  fontWeight: FontWeight.w600,
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                decoration: BoxDecoration(
                  color: palette.surface,
                  borderRadius: BorderRadius.circular(6),
                  border: Border.all(color: palette.divider),
                ),
                child: Text(
                  explanation.provenanceLabel,
                  style: TextStyle(
                    color: palette.brand,
                    fontSize: LingferTokens.fontSizeCaption - 2,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Text(
            explanation.glossReason,
            style: TextStyle(
              color: palette.ink,
              fontSize: LingferTokens.fontSizeCaption,
              height: 1.45,
            ),
          ),
          for (final fact in explanation.activityFacts) ...<Widget>[
            const SizedBox(height: 4),
            Text(
              '• $fact',
              style: TextStyle(
                color: palette.inkSecondary,
                fontSize: LingferTokens.fontSizeCaption - 1,
                height: 1.4,
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Renders a standalone `我认识` word inside `生词 → 已掌握` (`L2`: `「认识」可以撤销`).
class KnownWordEntryTile extends ConsumerWidget {
  const KnownWordEntryTile({required this.profile, super.key});

  final VocabProfile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = LingferAppTheme.paletteOf(context);
    final lexicon = ref.watch(lexiconDataSourceProvider).asData?.value;
    final lexEntry = lexicon?.lookup(profile.lemma);
    final briefSense = lexEntry?.fullZh.split('\n').first ?? '已标为认识';
    final provLabel =
        provenanceBadgeLabel(profile.stateSource, isKnownOrMastered: true);

    return LingferSurfaceCard(
      key: ValueKey<String>('known_word_tile_${profile.lemma}'),
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
      onTap: () {
        HapticFeedback.lightImpact();
        LingferBottomSheetShell.show<void>(
          context: context,
          builder: (_) => KnownWordProfileSheet(profile: profile),
        );
      },
      child: Row(
        children: <Widget>[
          Container(
            width: 3,
            height: 36,
            decoration: BoxDecoration(
              color: palette.success.withValues(alpha: 0.75),
              borderRadius: BorderRadius.circular(2),
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  children: <Widget>[
                    Flexible(
                      child: Text(
                        profile.lemma,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontFamily: LingferTokens.bodySerifFamily,
                          color: palette.ink,
                          fontSize: LingferTokens.fontSizeCardTitle + 0.5,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 6,
                        vertical: 1.5,
                      ),
                      decoration: BoxDecoration(
                        color: palette.background,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: palette.divider, width: 0.65),
                      ),
                      child: Text(
                        provLabel,
                        style: TextStyle(
                          color: palette.inkSecondary,
                          fontSize: 10.5,
                          fontWeight: FontWeight.w500,
                        ),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 3),
                Text(
                  briefSense,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: palette.inkSecondary,
                    fontSize: LingferTokens.fontSizeCaption,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: LingferTokens.space8),
          GestureDetector(
            key: ValueKey<String>('undo_known_tile_btn_${profile.lemma}'),
            behavior: HitTestBehavior.opaque,
            onTap: () {
              HapticFeedback.selectionClick();
              ref.read(vocabServiceProvider).undoMarkWordKnown(profile.lemma);
            },
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              decoration: BoxDecoration(
                color: LingferTokens.segmentedTrackColor(palette),
                borderRadius: BorderRadius.circular(10),
                border: Border.all(color: palette.divider, width: 0.75),
              ),
              child: Text(
                LingferProfileStrings.undoKnownAction,
                style: TextStyle(
                  color: palette.brand,
                  fontSize: LingferTokens.fontSizeCaption - 1,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Detail sheet for a standalone `我认识` word, offering dictionary lookup,
/// local archive explanation, and 1-tap undo (`L2`).
class KnownWordProfileSheet extends ConsumerWidget {
  const KnownWordProfileSheet({required this.profile, super.key});

  final VocabProfile profile;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = LingferAppTheme.paletteOf(context);
    final lexicon = ref.watch(lexiconDataSourceProvider).asData?.value;
    final lexEntry = lexicon?.lookup(profile.lemma);

    return LingferBottomSheetShell(
      title: profile.lemma,
      maxHeightFactor: 0.78,
      trailing: profile.lastBookTitle.trim().isNotEmpty
          ? LingferLevelBadge(label: profile.lastBookTitle.trim())
          : null,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              LingferStrings.dictionarySenseLabel,
              style: TextStyle(
                color: palette.inkSecondary,
                fontSize: LingferTokens.fontSizeCaption,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: LingferTokens.space4),
            Text(
              lexEntry != null && lexEntry.fullZh.isNotEmpty
                  ? lexEntry.fullZh
                  : LingferStrings.wordNotInDictionary,
              style: TextStyle(
                color: palette.ink,
                fontSize: LingferTokens.fontSizeBody,
                height: 1.45,
              ),
            ),
            const SizedBox(height: LingferTokens.space16),
            VocabArchiveExplanationCard(
              profile: profile,
              isKnownOrMastered: true,
              isLearningInVocab: false,
              lemma: profile.lemma,
            ),
            const SizedBox(height: LingferTokens.space16),
            LingferPrimaryButton(
              key: const Key('known_sheet_undo_button'),
              label: LingferProfileStrings.undoKnownRestoreAction,
              icon: CupertinoIcons.arrow_uturn_left,
              onPressed: () async {
                await ref
                    .read(vocabServiceProvider)
                    .undoMarkWordKnown(profile.lemma);
                if (context.mounted) Navigator.of(context).pop();
              },
            ),
          ],
        ),
      ),
    );
  }
}

class EmptyVocabPlaceholderCard extends StatelessWidget {
  const EmptyVocabPlaceholderCard({
    required this.isMasteredTab,
    super.key,
  });

  final bool isMasteredTab;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final isDark = palette.brightness == Brightness.dark;
    final badgeTint =
        isDark ? LingferTokens.brandTintDark : LingferTokens.brandTintLight;
    final titleText = isMasteredTab
        ? LingferStrings.noMasteredVocabTitle
        : LingferStrings.noVocabTitle;

    return Center(
      child: LingferSurfaceCard(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: <Widget>[
            Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                color: badgeTint,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Icon(
                isMasteredTab
                    ? CupertinoIcons.checkmark_seal
                    : CupertinoIcons.bookmark,
                color: palette.brand,
                size: 24,
              ),
            ),
            const SizedBox(height: 14),
            Text(
              titleText,
              style: TextStyle(
                fontFamily: LingferTokens.editorialHeadingFontFor(titleText),
                fontFamilyFallback: LingferTokens.displaySerifFallback,
                color: palette.ink,
                fontSize: LingferTokens.fontSizeCardTitle,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: LingferTokens.space8),
            Text(
              isMasteredTab
                  ? LingferStrings.noMasteredVocabSubtitle
                  : LingferStrings.noVocabSubtitle,
              textAlign: TextAlign.center,
              style: TextStyle(
                color: palette.inkSecondary,
                fontSize: LingferTokens.fontSizeCaption,
                height: 1.5,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
