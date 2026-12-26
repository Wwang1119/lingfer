import '../../../core/db/vocab_dao.dart';
import '../domain/review_question.dart';
import '../domain/review_quiz_engine.dart';
import 'vocab_service.dart';

enum ReviewResult { unchanged, refreshed, removed, answered, busy }

/// A review round owns its source examples, retry order and first-attempt
/// accounting. The queue moves only after the SQLite transaction commits.
class ReviewRound {
  ReviewRound._(this._service, this.sourceKey, List<VocabWithSource> items)
    : _queue = ReviewSessionQueue<ReviewQuestion>(
        initialItems: [
          for (final item in items)
            ReviewQuestion(item, item.contextForSource(sourceKey)),
        ],
        idOf: (q) => q.entry.id,
      );

  final VocabService _service;
  final String? sourceKey;
  final ReviewSessionQueue<ReviewQuestion> _queue;
  bool _busy = false;

  ReviewQuestion get current => _queue.current;
  bool get isFinished => _queue.isFinished;
  bool get isCurrentRequeued => _queue.isCurrentRequeued;
  int get completedUniqueCount => _queue.completedUniqueCount;
  int get totalUnique => _queue.totalUnique;
  int get firstAttemptRememberedCount => _queue.firstAttemptRememberedCount;
  int get pendingCount => _queue.pendingCount;

  static Future<ReviewRound> load(
    VocabService service, {
    String? source,
    DateTime? now,
  }) async {
    final dao = service.vocabDao;
    final asOf = now ?? DateTime.now();
    final filter = source?.trim() ?? '';
    Future<List<VocabWithSource>> fetch() => filter.isNotEmpty
        ? dao.getReviewsBySource(sourceKey: filter, asOf: asOf, limit: 30)
        : dao.getDueReviews(asOf: asOf, limit: 20);
    var items = await fetch();
    if (await service.repairEmptySentences(batch: items) > 0) {
      items = await fetch();
    }
    return ReviewRound._(service, filter.isEmpty ? null : filter, items);
  }

  /// Keep the same usage after a successful re-link, even if its previous
  /// book ID was the source filter. Ignore a deleted or externally graded card.
  ReviewQuestion? _recheck(ReviewQuestion shown, VocabWithSource? fresh) {
    if (fresh == null ||
        fresh.isMastered ||
        fresh.entry.status != shown.entry.status ||
        fresh.entry.lemma != shown.lemma ||
        fresh.reviewState != shown.item.reviewState) {
      return null;
    }
    if (sourceKey == null) return ReviewQuestion(fresh, fresh.primaryContext);
    final id = shown.example?.id;
    final row = fresh.contexts.where((c) => c.id == id).firstOrNull;
    if (row != null) return ReviewQuestion(fresh, row);
    if (!fresh.allSourceKeys.contains(sourceKey)) return null;
    return ReviewQuestion(fresh, fresh.contextForSource(sourceKey));
  }

  Future<ReviewResult> refresh() => _process();
  Future<ReviewResult> answer({
    required bool correct,
    bool mastered = false,
    DateTime? now,
  }) => _process(correct: correct, mastered: mastered && correct, now: now);

  Future<ReviewResult> _process({
    bool? correct,
    bool mastered = false,
    DateTime? now,
  }) async {
    if (_busy || isFinished) return ReviewResult.busy;
    _busy = true;
    final question = current;
    final dao = _service.vocabDao;
    try {
      final (
        status,
        replacement,
      ) = await dao.transaction<(ReviewResult, ReviewQuestion?)>(() async {
        Future<VocabWithSource?> read() =>
            dao.getVocabWithSourceById(question.entry.id);
        final checked = _recheck(question, await read());
        if (checked == null) return (ReviewResult.removed, null);
        if (!question.samePrompt(checked)) {
          return (ReviewResult.refreshed, checked);
        }
        if (correct == null) return (ReviewResult.unchanged, checked);
        final result = _queue.previewAnswer(
          isCorrect: correct,
          markMastered: mastered,
        );
        if (result.shouldWriteSm2) {
          await _service.submitReviewGrade(
            item: checked.item,
            grade: result.sm2Grade,
            forceMastered: mastered,
            now: now,
          );
        } else if (mastered) {
          await _service.toggleSavedCard(checked.item, now: now);
        }
        if (correct) return (ReviewResult.answered, null);
        final saved = await read();
        if (saved == null) throw const ReviewSnapshotChanged();
        return (ReviewResult.answered, ReviewQuestion(saved, checked.example));
      });

      if (replacement != null) _queue.replaceCurrent(replacement);
      if (status == ReviewResult.removed) _queue.discardCurrent();
      if (status == ReviewResult.answered) {
        _queue.submitCurrentAnswer(isCorrect: correct!, markMastered: mastered);
      }
      return status;
    } finally {
      _busy = false;
    }
  }
}
