import '../../../app/strings.dart';
import '../../lexicon/domain/lexicon_models.dart';

const String onboardingPreviewParagraph =
    'Science progresses not merely by accumulating isolated observations, '
    'but by scrutinized hypotheses that illuminate ubiquitous phenomena '
    'across contemporary disciplines.';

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
  OnboardingGoalOption('不备考，只是想读原著', 4),
];

const Map<String, LexiconEntry> onboardingFallbackEntries =
    <String, LexiconEntry>{
  'accumulate': LexiconEntry(
    word: 'accumulate',
    phonetic: 'əˈkjuːmjəleɪt',
    level: 4,
    frq: 4800,
    shortZh: '积累',
    fullZh: 'v. 积累；积聚',
  ),
  'scrutinize': LexiconEntry(
    word: 'scrutinize',
    phonetic: 'ˈskruːtənaɪz',
    level: 6,
    frq: 14200,
    shortZh: '仔细审查',
    fullZh: 'v. 详细检查；仔细审查',
  ),
  'hypothesis': LexiconEntry(
    word: 'hypothesis',
    phonetic: 'haɪˈpɒθəsɪs',
    level: 5,
    frq: 6300,
    shortZh: '假说',
    fullZh: 'n. 假说；假设',
  ),
  'illuminate': LexiconEntry(
    word: 'illuminate',
    phonetic: 'ɪˈluːmɪneɪt',
    level: 5,
    frq: 8900,
    shortZh: '阐明',
    fullZh: 'v. 阐明；照亮',
  ),
  'ubiquitous': LexiconEntry(
    word: 'ubiquitous',
    phonetic: 'juːˈbɪkwɪtəs',
    level: 7,
    frq: 16500,
    shortZh: '无所不在的',
    fullZh: 'adj. 无所不在的；普遍存在的',
  ),
  'phenomenon': LexiconEntry(
    word: 'phenomenon',
    phonetic: 'fəˈnɒmɪnən',
    level: 4,
    frq: 3900,
    shortZh: '现象',
    fullZh: 'n. 现象；奇事',
  ),
  'contemporary': LexiconEntry(
    word: 'contemporary',
    phonetic: 'kənˈtempərəri',
    level: 4,
    frq: 2800,
    shortZh: '当代的',
    fullZh: 'adj. 当代的；同时代的',
  ),
};

const Map<String, String> onboardingFallbackForms = <String, String>{
  'accumulating': 'accumulate',
  'scrutinized': 'scrutinize',
  'hypotheses': 'hypothesis',
  'phenomena': 'phenomenon',
};
