import 'package:characters/characters.dart';

import '../../../core/reading/academic_text.dart';
import 'paper_index.dart';

/// Extractive hints only. Never compose a sentence or infer a conclusion.
abstract final class PaperSignals {
  static final _formula = RegExp(
    r'[∑∫∏√≈±≤≥]|[a-zA-Z0-9)]\s*(?:=|≠)\s*[-0-9a-zA-Z(]',
  );
  static final _end = RegExp(r'(?:[。！？!?]+|[.](?=\s|$|["”’)]))["”’」』)]*');
  static final _shortName = RegExp(
    r'(?:\b(?:dr|mr|mrs|ms|vs|e\.g|i\.e|fig|eq|ref|no|et al)|\b[A-Z])\.$',
    caseSensitive: false,
  );
  static final _abstract = RegExp(
    r'^(?:abstract|summary|摘要)\b|^摘要',
    caseSensitive: false,
  );
  static final _ignored = RegExp(
    r'^(?:references|bibliography|acknowledg(?:e)?ments?|参考文献|致谢)',
    caseSensitive: false,
  );

  static final _sectionRoles = {
    PaperTopic.question: RegExp(
      r'^(?:aims?|objectives?|research questions?|研究问题|研究目的)',
      caseSensitive: false,
    ),
    PaperTopic.methods: RegExp(
      r'^(?:method|materials and methods|procedure|experiment|participants|data|方法|研究方法|实验|数据)',
      caseSensitive: false,
    ),
    PaperTopic.findings: RegExp(
      r'^(?:results?|findings|conclusion|结果|研究结果|结论)',
      caseSensitive: false,
    ),
    PaperTopic.limits: RegExp(
      r'^(?:limitations?|局限|研究局限|不足)',
      caseSensitive: false,
    ),
  };
  static final _keywords = {
    PaperTopic.limits: RegExp(
      r'\b(?:limitations?|limited by|cannot (?:infer|establish|rule out|generalize)|may not (?:apply|generalize)|not (?:necessarily )?(?:causal|generalizable)|small sample|underpowered|selection bias|further research|only tested)\b|局限|不足之处|样本(?:量)?(?:较|过)?小|无法推断|不能推广|无法证明|不代表因果',
      caseSensitive: false,
    ),
    PaperTopic.question: RegExp(
      r'\b(?:we (?:aim(?:ed)?|ask(?:ed)?|investigat(?:e|ed)|examin(?:e|ed)|explor(?:e|ed)|stud(?:y|ied)|test(?:ed)? whether)|research questions?|(?:study|paper) (?:aims?|investigates?|examines?|explores?)|objective (?:is|was)|purpose of)\b|旨在|研究目的|研究问题|探讨|我们研究',
      caseSensitive: false,
    ),
    PaperTopic.methods: RegExp(
      r'\b(?:we (?:used?|recruited|collected|random(?:ly|ized)|analy[sz]ed|compared|conducted|trained)|participants were|randomized trial|cross-sectional|measured using|surveyed)\b|采用|随机分组|招募|实验设计|收集了|研究方法|对照组',
      caseSensitive: false,
    ),
    PaperTopic.findings: RegExp(
      r'\b(?:we (?:found|observed|show(?:ed)?|report(?:ed)?)|results? (?:show(?:ed|s)?|indicat(?:e|ed)|suggest(?:ed)?)|did not (?:improve|increase|decrease)|was (?:not )?significant|no significant|increased by|decreased by|was associated with)\b|结果(?:显示|表明)|我们发现|未见显著|显著(?:提高|降低)|无显著差异',
      caseSensitive: false,
    ),
  };

  static String _normalized(String title) => title.trim().replaceFirst(
    RegExp(r'^(?:\d+(?:\.\d+)*|[IVX]{1,5})[.]?\s+'),
    '',
  );
  static bool isAbstract(String title) =>
      _abstract.hasMatch(_normalized(title));
  static bool isReferences(String title) =>
      _ignored.hasMatch(_normalized(title));
  static bool formula(String text) => _formula.hasMatch(text);

  static PaperSourceLine firstLine(PaperAnchor anchor, String content) {
    final trimmed = content.trim();
    final start = content.length - content.trimLeft().length;
    return PaperSourceLine(
      anchor,
      start,
      trimmed.characters.take(180).toString(),
    );
  }

  static Iterable<({int start, String sentence})> _sentences(
    String text,
  ) sync* {
    int previous = 0;
    for (final end in _end.allMatches(text)) {
      if (text[end.start] == '.' &&
          _shortName.hasMatch(
            text.substring((end.end - 10).clamp(previous, end.end), end.end),
          )) {
        continue;
      }
      final source = text.substring(previous, end.end);
      final sentence = source.trim();
      if (sentence.isNotEmpty) {
        yield (
          start: previous + source.length - source.trimLeft().length,
          sentence: sentence,
        );
      }
      previous = end.end;
    }
    final rest = text.substring(previous);
    if (rest.trim().isNotEmpty) {
      yield (
        start: previous + rest.length - rest.trimLeft().length,
        sentence: rest.trim(),
      );
    }
  }

  static void extract({
    required Map<PaperTopic, PaperSourceLine> into,
    required PaperAnchor anchor,
    required String title,
    required String text,
  }) {
    final section = _normalized(title);
    if (isReferences(section)) return;
    final sectionRole = _sectionRoles.entries
        .where((e) => e.value.hasMatch(section))
        .firstOrNull
        ?.key;
    for (final match in _sentences(text)) {
      final sentence = match.sentence;
      // No selective trimming of a comparison, qualification, number or unit.
      if (sentence.length < 8 ||
          sentence.length > 650 ||
          AcademicText.caption(sentence)) {
        continue;
      }
      final role = _keywords.entries
          .where((entry) => entry.value.hasMatch(sentence))
          .firstOrNull
          ?.key;
      final target = role ?? sectionRole;
      if (target == null) continue;
      final score =
          (role == target ? 3 : 0) +
          (sectionRole == target ? 2 : 0) +
          (isAbstract(section) ? 1 : 0);
      final prior = into[target];
      if (prior == null ||
          score > prior.score ||
          (score == prior.score && target == PaperTopic.limits)) {
        into[target] = PaperSourceLine(
          anchor,
          match.start,
          sentence,
          score: score,
        );
      }
    }
  }
}
