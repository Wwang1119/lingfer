import '../../../app/strings.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/tables.dart';
import '../../lexicon/domain/personal_hint.dart';
import '../../settings/data/reading_prefs.dart';
import 'sm2.dart';

/// Current deterministic gloss-explanation & profile rule version (`L2`).
const int kVocabProfileRuleVersion = 1;

/// Formats [dt] into a logical study-day token (`YYYY-MM-DD`) anchored at
/// `04:00` local time (`Sm2State.logicalDayAnchor`).
String formatLogicalStudyDay(DateTime dt) {
  final anchor = Sm2State.logicalDayAnchor(dt);
  final m = anchor.month.toString().padLeft(2, '0');
  final d = anchor.day.toString().padLeft(2, '0');
  return '${anchor.year}-$m-$d';
}

DateTime? _tryParseLogicalDay(String token) {
  final parts = token.trim().split('-');
  if (parts.length != 3) return null;
  final y = int.tryParse(parts[0]);
  final m = int.tryParse(parts[1]);
  final d = int.tryParse(parts[2]);
  if (y == null ||
      y < 1 ||
      y > 9999 ||
      m == null ||
      m < 1 ||
      m > 12 ||
      d == null ||
      d < 1 ||
      d > 31) {
    return null;
  }
  final value = DateTime(y, m, d, 4);
  if (formatLogicalStudyDay(value) != token.trim()) {
    return null;
  }
  return value;
}

List<String> parseLookupStudyDays(String csv) {
  if (csv.trim().isEmpty) return const <String>[];
  return csv
      .split(',')
      .map((s) => s.trim())
      .where((s) => _tryParseLogicalDay(s) != null)
      .toSet()
      .toList()
    ..sort();
}

/// Deduplicates same-day lookups and bounds stored history to trailing
/// [retentionDays] (at most [maxDays] unique days) so no clickstream is stored.
String mergeLookupStudyDay(
  String existingCsv,
  DateTime now, {
  int retentionDays = 30,
  int maxDays = 14,
}) {
  final todayToken = formatLogicalStudyDay(now);
  final today = Sm2State.logicalDayAnchor(now);
  final cutoff = DateTime(
    today.year,
    today.month,
    today.day - retentionDays + 1,
    4,
  );
  final days = <String>{
    for (final tok in parseLookupStudyDays(existingCsv))
      if (!_tryParseLogicalDay(tok)!.isBefore(cutoff)) tok,
    todayToken,
  }.toList()..sort();
  if (days.length > maxDays) {
    return days.sublist(days.length - maxDays).join(',');
  }
  return days.join(',');
}

/// Counts distinct active-lookup days within trailing [windowDays] (default 14).
int countLookupDaysWithinWindow(
  String csv,
  DateTime asOf, {
  int windowDays = 14,
}) {
  if (csv.trim().isEmpty) return 0;
  final todayAnchor = Sm2State.logicalDayAnchor(asOf);
  final cutoff = DateTime(
    todayAnchor.year,
    todayAnchor.month,
    todayAnchor.day - windowDays + 1,
    4,
  );
  var count = 0;
  for (final tok in parseLookupStudyDays(csv)) {
    final dt = _tryParseLogicalDay(tok);
    if (dt != null && !dt.isBefore(cutoff) && !dt.isAfter(todayAnchor)) {
      count++;
    }
  }
  return count;
}

/// Whether [profile] qualifies for personalized hint promotion when
/// `adaptiveGlossEnabled` is active.
bool shouldPromoteByPersonalProfile(VocabProfile? profile, DateTime asOf) {
  if (profile == null) return false;
  if (profile.userState == VocabProfileUserState.known ||
      profile.userState == VocabProfileUserState.mastered) {
    return false;
  }
  return needsPersonalHint(
    lookupDays14d: countLookupDaysWithinWindow(profile.recentLookupDays, asOf),
    recentFirstAttemptLapses: profile.recentFirstAttemptLapses,
    lastReviewOutcome: profile.lastReviewOutcome,
  );
}

String humanLevelLabel(int level) => switch (level) {
  1 || 2 => LingferStrings.levelGk,
  3 => LingferStrings.levelCet4,
  4 => LingferStrings.levelCet6,
  5 => LingferStrings.levelKy,
  6 => LingferStrings.levelToefl,
  >= 7 => '专八 / GRE',
  _ => '词表外',
};

String provenanceBadgeLabel(
  String stateSource, {
  bool isKnownOrMastered = false,
}) {
  return switch (stateSource) {
    VocabStateSource.manual => isKnownOrMastered ? '手动标为认识' : '生词本学习中',
    VocabStateSource.algorithm => '背熟自动掌握',
    _ => isKnownOrMastered ? '之前已掌握' : '生词本学习中',
  };
}

/// Plain-Chinese explanation of why reading prompts appear or stay hidden (`L2`).
/// Keeps `ruleVersion` & `revision` strictly as internal model fields (never
/// exposed as debug numbers in the UI) and never fabricates vocabulary sizes.
class WordProfileExplanation {
  const WordProfileExplanation({
    required this.provenanceLabel,
    required this.glossReason,
    required this.activityFacts,
    required this.ruleVersion,
    required this.revision,
  });

  final String provenanceLabel;
  final String glossReason;
  final List<String> activityFacts;
  final int ruleVersion;
  final int revision;
}

WordProfileExplanation explainWordProfileAndGloss({
  required VocabProfile? profile,
  required bool isKnownOrMastered,
  required bool isLearningInVocab,
  required int wordLevel,
  required ReadingPrefs prefs,
  DateTime? asOf,
}) {
  final now = asOf ?? DateTime.now();
  final src = profile?.stateSource ?? VocabStateSource.unknown;
  final prov = provenanceBadgeLabel(
    isLearningInVocab && src == VocabStateSource.unknown
        ? VocabStateSource.manual
        : src,
    isKnownOrMastered: isKnownOrMastered,
  );
  final lookupDays14d = profile == null
      ? 0
      : countLookupDaysWithinWindow(profile.recentLookupDays, now);
  final lapses = profile?.recentFirstAttemptLapses ?? 0;

  final needsHelp = needsPersonalHint(
    lookupDays14d: lookupDays14d,
    recentFirstAttemptLapses: lapses,
    lastReviewOutcome: profile?.lastReviewOutcome ?? VocabReviewOutcome.none,
  );

  final String reason;
  if (!prefs.readingLanguage.isEnglish) {
    reason = '当前语言不标英文词注，点选单词仍可查词。';
  } else if (!prefs.glossEnabled) {
    reason = '当前已关闭正文中文词注，点选单词时再显示释义。';
  } else if (isKnownOrMastered) {
    reason = switch (src) {
      VocabStateSource.manual =>
        '你点过「我认识」，正文不再自动标提示；遇到别的意思仍可点词查看或收进生词本，点错了也能随时撤销。',
      VocabStateSource.algorithm =>
        '背单词进度已达标，正文不再自动标提示；遇到新意思可单独存例句，忘了也能点「重新学习」。',
      _ => '之前已归入已掌握，正文不再自动标提示；遇到新意思可单独存例句，也可点「重新学习」。',
    };
  } else if (isLearningInVocab) {
    reason = (prefs.adaptiveGlossEnabled && needsHelp)
        ? '正在生词本里学习。最近反复查过或复习没答上来，正文会按密度优先显示中文提示。'
        : '正在生词本里学习，正文会用虚线轻轻标出，不再重复标中文小字。';
  } else if (prefs.adaptiveGlossEnabled && needsHelp) {
    reason = lookupDays14d >= 2
        ? '最近两周你有 $lookupDays14d 天查过它，正文会按密度优先显示中文提示。'
        : '上次复习没答上来，正文会按密度优先显示中文提示。';
  } else if (wordLevel > prefs.userLevel) {
    reason = '超出你选的${humanLevelLabel(prefs.userLevel)}范围，正文里会按密度自动标中文提示。';
  } else if (wordLevel > 0) {
    reason = '在你选的${humanLevelLabel(prefs.userLevel)}范围内，默认不标提示，免得看书眼花。';
  } else {
    reason = '不在常规分级词表内，默认不自动标提示，点词可随时查看。';
  }

  final facts = <String>[];
  if (lookupDays14d >= 2) {
    facts.add('最近两周有 $lookupDays14d 天查过这个词');
  }
  if (profile != null && profile.lastReviewOutcome != VocabReviewOutcome.none) {
    if (profile.lastReviewOutcome == VocabReviewOutcome.remembered) {
      facts.add('上次复习答对了');
    } else {
      facts.add(lapses >= 2 ? '最近复习有 $lapses 次没答上来' : '上次复习没答上来');
    }
  }

  return WordProfileExplanation(
    provenanceLabel: prov,
    glossReason: reason,
    activityFacts: facts,
    ruleVersion: profile?.ruleVersion ?? kVocabProfileRuleVersion,
    revision: profile?.revision ?? 1,
  );
}
