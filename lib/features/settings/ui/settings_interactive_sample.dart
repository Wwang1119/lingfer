import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../lexicon/data/lexicon_repository.dart';
import '../../lexicon/domain/gloss_selector.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../../reader/domain/reading_mode.dart';
import '../../reader/ui/glossed_paragraph_text.dart';
import '../../reader/ui/word_lookup_sheet.dart';
import '../data/reading_prefs.dart';

/// Offline fallback lexicon matching `assets/lexicon/lexicon.db` word levels 1:1
/// (`significant=3`, `subtle=4`, `clarity=5`, `accumulation=6`, `ubiquitous=7`)
/// so every level (`2..6`) and density (`少/适中/多`) produces a distinct live state.
final InMemoryLexiconDataSource kSettingsSampleFallbackLexicon =
    InMemoryLexiconDataSource(
  entries: const <String, LexiconEntry>{
    'statistically': LexiconEntry(
      word: 'statistically',
      phonetic: 'stəˈtɪstɪkli',
      level: 5,
      frq: 5475,
      shortZh: '统计上',
      fullZh: 'adv. 统计上地',
    ),
    'repeated': LexiconEntry(
      word: 'repeated',
      phonetic: 'rɪˈpiːtɪd',
      level: 0,
      frq: 5546,
      shortZh: '重复的',
      fullZh: 'adj. 重复的，再三的',
    ),
    'trial': LexiconEntry(
      word: 'trial',
      phonetic: 'ˈtraɪəl',
      level: 2,
      frq: 898,
      shortZh: '试验',
      fullZh: 'n. 试验；考验；审讯',
    ),
    'difference': LexiconEntry(
      word: 'difference',
      phonetic: 'ˈdɪfrəns',
      level: 1,
      frq: 496,
      shortZh: '差异',
      fullZh: 'n. 不同，差异',
    ),
    'habit': LexiconEntry(
      word: 'habit',
      phonetic: 'ˈhæbɪt',
      level: 1,
      frq: 2308,
      shortZh: '习惯',
      fullZh: 'n. 习惯，习性',
    ),
    'patience': LexiconEntry(
      word: 'patience',
      phonetic: 'ˈpeɪʃns',
      level: 2,
      frq: 4177,
      shortZh: '耐性',
      fullZh: 'n. 耐性，忍耐',
    ),
    'preserve': LexiconEntry(
      word: 'preserve',
      phonetic: 'prɪˈzɜːv',
      level: 2,
      frq: 2209,
      shortZh: '保持',
      fullZh: 'vt. 保护，保持，维持',
    ),
    'ordinary': LexiconEntry(
      word: 'ordinary',
      phonetic: 'ˈɔːdnri',
      level: 2,
      frq: 2268,
      shortZh: '平常的',
      fullZh: 'adj. 平常的，普通的',
    ),
    'significant': LexiconEntry(
      word: 'significant',
      phonetic: 'sɪɡˈnɪfɪkənt',
      level: 3,
      frq: 719,
      shortZh: '重要的',
      fullZh: 'adj. 重要的；统计显著的；值得注意的',
    ),
    'subtle': LexiconEntry(
      word: 'subtle',
      phonetic: 'ˈsʌtl',
      level: 4,
      frq: 3435,
      shortZh: '敏锐的',
      fullZh: 'adj. 微妙的；精细的；敏锐的',
    ),
    'clarity': LexiconEntry(
      word: 'clarity',
      phonetic: 'ˈklærəti',
      level: 5,
      frq: 5443,
      shortZh: '清楚',
      fullZh: 'n. 清楚，明晰',
    ),
    'accumulation': LexiconEntry(
      word: 'accumulation',
      phonetic: 'əˌkjuːmjəˈleɪʃn',
      level: 6,
      frq: 8460,
      shortZh: '积聚',
      fullZh: 'n. 积聚，累积',
    ),
    'ubiquitous': LexiconEntry(
      word: 'ubiquitous',
      phonetic: 'juːˈbɪkwɪtəs',
      level: 7,
      frq: 8148,
      shortZh: '无所不在的',
      fullZh: 'adj. 无所不在的；普遍存在的',
    ),
  },
  forms: const <String, String>{
    'trials': 'trial',
    'preserves': 'preserve',
    'fills': 'fill',
    'evenings': 'evening',
    'streets': 'street',
    'lamps': 'lamp',
  },
);

/// Shared interactive sample for Settings (`R1` + `R2` + `R3`):
/// responds live to `词汇等级`, `注释密度`, `默认阅读模式`, and `阅读字号`, and opens
/// an offline lookup card on word tap without network requests or DB writes.
class SettingsInteractiveSample extends ConsumerStatefulWidget {
  const SettingsInteractiveSample({
    required this.prefs,
    this.sampleText = LingferStrings.settingsSharedSampleBody,
    this.showTapHint = true,
    super.key,
  });

  final ReadingPrefs prefs;
  final String sampleText;
  final bool showTapHint;

  @override
  ConsumerState<SettingsInteractiveSample> createState() =>
      _SettingsInteractiveSampleState();
}

class _SettingsInteractiveSampleState
    extends ConsumerState<SettingsInteractiveSample> {
  final Set<String> _ephemeralSaved = <String>{};
  final Set<String> _ephemeralKnown = <String>{};

  ReadingMode _effectiveSampleMode(String? modeKey) => switch (modeKey) {
        'reading' => ReadingMode.reading,
        'parallel' => ReadingMode.parallel,
        _ => ReadingMode.study,
      };

  void _openOfflineLookup(BuildContext context, TappedWordContext wordCtx) {
    final mode = _effectiveSampleMode(widget.prefs.newBookDefaultMode);
    LingferBottomSheetShell.show<void>(
      context: context,
      useRootNavigator: true,
      builder: (_) => _OfflineSettingsLookupSheet(
        wordCtx: wordCtx,
        readingMode: mode,
        initiallySaved: _ephemeralSaved.contains(wordCtx.lemma),
        onEphemeralSave: () {
          if (mounted) setState(() => _ephemeralSaved.add(wordCtx.lemma));
        },
        onEphemeralMarkKnown: () {
          if (mounted) setState(() => _ephemeralKnown.add(wordCtx.lemma));
        },
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final prefs = widget.prefs;
    final scale = prefs.typographyScale;
    final isEnglish = prefs.readingLanguage.isEnglish;
    final sampleMode = _effectiveSampleMode(prefs.newBookDefaultMode);
    final showInlineRuby = isEnglish &&
        prefs.glossEnabled &&
        sampleMode == ReadingMode.study;
    final showWordMarks = isEnglish && sampleMode != ReadingMode.parallel;

    final lexicon = ref.watch(lexiconDataSourceProvider).asData?.value ??
        kSettingsSampleFallbackLexicon;
    final glosses = isEnglish
        ? selectGlosses(
            paragraph: widget.sampleText,
            userLevel: prefs.userLevel,
            density: prefs.glossDensity,
            glossEnabled: prefs.glossEnabled && sampleMode != ReadingMode.parallel,
            knownLemmas: _ephemeralKnown,
            vocabLemmas: _ephemeralSaved,
            lexicon: lexicon,
          )
        : const <WordGloss>[];

    return Container(
      key: const Key('settings_font_size_preview'),
      padding: const EdgeInsets.all(LingferTokens.space16),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(LingferTokens.space12),
        border: Border.all(color: palette.divider),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          GlossedParagraphText(
            key: const Key('settings_interactive_sample_paragraph'),
            paragraphId: 'settings-shared-sample',
            text: widget.sampleText,
            glosses: glosses,
            fontSize: scale.bodyFontSize,
            glossEnabled: showInlineRuby,
            showWordMarks: showWordMarks,
            lexicon: lexicon,
            onWordTap: isEnglish
                ? (wordCtx) => _openOfflineLookup(context, wordCtx)
                : null,
          ),
          if (isEnglish && sampleMode == ReadingMode.parallel) ...<Widget>[
            const SizedBox(height: LingferTokens.space12),
            Container(
              key: const Key('settings_sample_parallel_translation'),
              padding: const EdgeInsets.only(left: LingferTokens.space12),
              decoration: BoxDecoration(
                border: Border(
                  left: BorderSide(
                    color: palette.gloss.withValues(alpha: 0.45),
                    width: 2.5,
                  ),
                ),
              ),
              child: Text(
                LingferStrings.settingsSharedSampleTranslation,
                style: TextStyle(
                  color: palette.inkSecondary,
                  fontSize: scale.translationFontSize,
                  height: 1.55,
                ),
              ),
            ),
          ],
          const SizedBox(height: LingferTokens.space12),
          Container(height: 1, color: palette.divider),
          const SizedBox(height: LingferTokens.space12),
          Text(
            LingferStrings.settingsFontPreviewSense,
            key: const Key('settings_preview_sense'),
            style: TextStyle(
              color: palette.ink,
              fontSize: scale.primarySenseFontSize,
              fontWeight: FontWeight.w600,
              height: 1.4,
            ),
          ),
          const SizedBox(height: LingferTokens.space4),
          Text(
            LingferStrings.settingsFontPreviewExample,
            key: const Key('settings_preview_example'),
            style: TextStyle(
              fontFamily: LingferTokens.bodySerifFamily,
              color: palette.inkSecondary,
              fontSize: scale.secondarySenseFontSize,
              height: 1.45,
            ),
          ),
          if (isEnglish && widget.showTapHint) ...<Widget>[
            const SizedBox(height: LingferTokens.space8),
            Text(
              LingferStrings.settingsSampleTapHint,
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

class _OfflineSettingsLookupSheet extends ConsumerStatefulWidget {
  const _OfflineSettingsLookupSheet({
    required this.wordCtx,
    required this.readingMode,
    required this.initiallySaved,
    required this.onEphemeralSave,
    required this.onEphemeralMarkKnown,
  });

  final TappedWordContext wordCtx;
  final ReadingMode readingMode;
  final bool initiallySaved;
  final VoidCallback onEphemeralSave;
  final VoidCallback onEphemeralMarkKnown;

  @override
  ConsumerState<_OfflineSettingsLookupSheet> createState() =>
      _OfflineSettingsLookupSheetState();
}

class _OfflineSettingsLookupSheetState
    extends ConsumerState<_OfflineSettingsLookupSheet> {
  late bool _saved;

  @override
  void initState() {
    super.initState();
    _saved = widget.initiallySaved;
  }

  @override
  Widget build(BuildContext context) {
    final fontSize = ref.watch(
      readingPrefsProvider.select((p) => p.readerFontSize),
    );
    return WordLookupSheet(
      contextInfo: widget.wordCtx,
      isAlreadySaved: _saved,
      readingMode: widget.readingMode,
      typography: ReaderTypographyScale.fromFontSize(fontSize),
      onFontSizeChanged: (next) =>
          ref.read(readingPrefsProvider.notifier).setReaderFontSize(next),
      onSaveVocab: () {
        setState(() => _saved = true);
        widget.onEphemeralSave();
      },
      onMarkKnown: () {
        widget.onEphemeralMarkKnown();
        Navigator.of(context).maybePop();
      },
    );
  }
}
