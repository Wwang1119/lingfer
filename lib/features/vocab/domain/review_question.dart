import '../../../core/db/app_database.dart';
import '../../../core/db/tables.dart';
import '../../../core/db/vocab_dao.dart';
import '../../lexicon/domain/lexicon_models.dart';
import 'review_quiz_engine.dart';

/// The prompt, choices, revealed answer and return link use one example.
/// A different sense of a homograph can be shown as an additional example
/// once the card has been revealed. It never becomes this question's answer.
class ReviewQuestion {
  const ReviewQuestion(this.item, this.example);
  final VocabWithSource item;
  final VocabContext? example;

  VocabEntry get entry => item.entry;
  String get lemma => entry.lemma;
  String get surface {
    final word = (example?.surface ?? entry.surface).trim();
    return word.isNotEmpty ? word : lemma;
  }

  String get sentence => example?.sentence ?? entry.sentence;
  String get sense => (example?.contextSense ?? entry.contextSense).trim();
  String get origin => sense.isEmpty
      ? VocabSenseSource.dictionary
      : example?.senseSource ?? entry.senseSource;
  String get title => example == null
      ? item.displaySourceTitle
      : item.titleForContext(example!);
  bool get hasSource =>
      (example?.bookId ?? entry.bookId).isNotEmpty ||
      sentence.trim().isNotEmpty;
  bool get available =>
      example == null ? item.bookExists : item.isBookLiveForContext(example!);
  Iterable<VocabContext> get otherExamples => item.contexts.where(
    (c) => c.id != example?.id && c.sentence.trim().isNotEmpty,
  );
  (int, int)? get gap => hasUsableContextSentence(sentence)
      ? locateTargetWordSpan(sentence: sentence, surface: surface, lemma: lemma)
      : null;
  bool get needsContext =>
      example != null && sense.isEmpty && item.contexts.length > 1;
  bool samePrompt(ReviewQuestion other) =>
      entry.id == other.entry.id &&
      lemma == other.lemma &&
      example?.id == other.example?.id &&
      surface == other.surface &&
      sentence == other.sentence &&
      sense == other.sense &&
      entry.dictSense == other.entry.dictSense &&
      needsContext == other.needsContext;

  List<QuizChoice> choices(LexiconDataSource lexicon, int seed) {
    if (needsContext) return const [];
    return buildReviewQuizChoices(
      lemma: lemma,
      contextSense: sense,
      dictSense: entry.dictSense,
      lexicon: lexicon,
      randomSeed: seed,
      allowDictionaryFallback: sentence.trim().isEmpty,
    );
  }
}
