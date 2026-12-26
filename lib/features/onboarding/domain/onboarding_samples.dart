import '../../../app/strings.dart';
import '../../lexicon/domain/lexicon_models.dart';

/// 33-word classic prose sample containing 5 well-spaced `level = 7` words so
/// Low / Medium / High densities visibly transition `1 -> 2 -> 4` across all
/// goal tiers (`CET-4` through `TOEFL`).
const String onboardingPreviewParagraph =
    'Every classic memoir captures quiet moments beyond daily monotony, '
    'showing how ordinary readers endure austere winters with calm patience, '
    'while ubiquitous city noise fades behind poignant letters '
    'kept safely inside old wooden desks.';

class OnboardingGoalOption {
  const OnboardingGoalOption(this.label, this.level);
  final String label;
  final int level;
}

const List<OnboardingGoalOption> onboardingGoalOptions = <OnboardingGoalOption>[
  OnboardingGoalOption(LingferStrings.levelCet4, 3),
  OnboardingGoalOption(LingferStrings.levelCet6, 4),
  OnboardingGoalOption(LingferStrings.levelKy, 5),
  OnboardingGoalOption(LingferStrings.levelIelts, 5),
  OnboardingGoalOption(LingferStrings.levelToefl, 6),
  OnboardingGoalOption(LingferWelcomeStrings.leisure, 4),
];

const Map<String, LexiconEntry> onboardingFallbackEntries =
    <String, LexiconEntry>{
      'memoir': LexiconEntry(
        word: 'memoir',
        phonetic: 'ˈmemwɑːr',
        level: 7,
        frq: 5572,
        shortZh: '传记',
        fullZh: 'n. 回忆录；自传；传记',
      ),
      'monotony': LexiconEntry(
        word: 'monotony',
        phonetic: 'məˈnɒtəni',
        level: 7,
        frq: 19859,
        shortZh: '单调',
        fullZh: 'n. 单调；千篇一律；乏味',
      ),
      'austere': LexiconEntry(
        word: 'austere',
        phonetic: 'ɒˈstɪə',
        level: 7,
        frq: 13720,
        shortZh: '严峻的',
        fullZh: 'adj. 严峻的；简朴的；克制的',
      ),
      'ubiquitous': LexiconEntry(
        word: 'ubiquitous',
        phonetic: 'juːˈbɪkwɪtəs',
        level: 7,
        frq: 8148,
        shortZh: '无所不在的',
        fullZh: 'adj. 无所不在的；普遍存在的',
      ),
      'poignant': LexiconEntry(
        word: 'poignant',
        phonetic: 'ˈpɔɪnjənt',
        level: 7,
        frq: 9665,
        shortZh: '辛酸的',
        fullZh: 'adj. 辛酸的；切中要害的；动人的',
      ),
    };

const Map<String, String> onboardingFallbackForms = <String, String>{
  'captures': 'capture',
  'moments': 'moment',
  'showing': 'show',
  'readers': 'reader',
  'winters': 'winter',
  'fades': 'fade',
  'letters': 'letter',
  'kept': 'keep',
  'desks': 'desk',
};
