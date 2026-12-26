import 'dart:async';

import 'package:drift/drift.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/features/paper_guide/domain/paper_index.dart';

import 'trial_plan.dart';

typedef FixtureReply =
    Future<String> Function(String input, Future<void> cancelled);

class TrialResult {
  final facts = <TrialFact>[];
  final failed = <int>[];
  final finished = <int>[];
  bool paused = false;
  bool get complete => !paused && failed.isEmpty;
}

/// One ephemeral test database per synthetic shelf. Reconstructing a runner
/// from that database simulates a process restart.
class TrialRunner {
  TrialRunner(
    this.db,
    this.plan,
    this.respond, {
    this.timeout = const Duration(seconds: 3),
  });
  final AppDatabase db;
  final TrialPlan plan;
  final FixtureReply respond;
  final Duration timeout;
  Future<TrialResult>? _job;
  Completer<void>? _stop;
  bool _clearing = false;

  String get _prefix => 'paper-trial:${paperDigest(plan.index.edition.id)}:';

  Future<TrialResult> run() {
    if (_clearing) throw const PaperScanCancelled();
    if (_job != null) return _job!;
    final signal = _stop = Completer<void>();
    return _job = _process(signal).whenComplete(() {
      _job = null;
      _stop = null;
    });
  }

  void pause() {
    final stop = _stop;
    if (stop != null && !stop.isCompleted) stop.complete();
  }

  Future<void> clear() async {
    _clearing = true;
    pause();
    try {
      try {
        await _job;
      } on PaperChanged {
        // Deletion during a request must not prevent local cleanup.
      }
      await (db.delete(
        db.aiCache,
      )..where((row) => row.key.like('$_prefix%'))).go();
    } finally {
      _clearing = false;
    }
  }

  Future<TrialResult> _process(Completer<void> stop) async {
    final result = TrialResult();
    final found = <({PaperTopic role, String text})>{};
    for (final (i, batch) in plan.batches.indexed) {
      if (stop.isCompleted) break;
      final key = '$_prefix${plan.id}:$i:${paperDigest(batch.wire)}';
      final requestStop = Completer<void>();
      try {
        if (!plan.index.edition.matches(
          await db.booksDao.getBookById(plan.index.edition.id),
        )) {
          throw const PaperChanged();
        }
        final anchors = batch.lines.values.map((e) => e.anchor).toSet();
        for (final a in anchors) {
          if (stop.isCompleted) break;
          if (!a.matches(await db.readerDao.getParagraphById(a.id))) {
            throw const PaperChanged();
          }
        }
        if (stop.isCompleted) break;
        final stored = await db.vocabDao.getCachedAiResponse(key);
        if (stop.isCompleted) break;
        List<TrialFact>? facts;
        if (stored != null) {
          try {
            facts = batch.validate(stored, cached: true);
          } on FormatException {
            // A bad cache entry is never trusted as an original citation.
          }
        }
        if (facts == null) {
          final reply = await Future.any([
            respond(batch.wire, requestStop.future),
            stop.future.then<String>((_) => throw const PaperScanCancelled()),
          ]).timeout(timeout);
          if (stop.isCompleted) break;
          facts = batch.validate(reply);
          final live = await db.booksDao.getBookById(plan.index.edition.id);
          if (!plan.index.edition.matches(live)) throw const PaperChanged();
          for (final fact in facts) {
            final source = fact.source;
            if (!source.matches(
              await db.readerDao.getParagraphById(source.anchor.id),
            )) {
              throw const PaperChanged();
            }
          }
          if (stop.isCompleted) break;
          await db.vocabDao.putCachedAiResponse(
            key: key,
            jsonValue: batch.references(facts),
            createdAt: DateTime.now(),
          );
        }
        for (final fact in facts) {
          if (found.add((role: fact.topic, text: fact.source.text))) {
            result.facts.add(fact);
          }
        }
        result.finished.add(i);
      } on PaperScanCancelled {
        break;
      } on PaperChanged {
        rethrow;
      } catch (_) {
        if (!stop.isCompleted) result.failed.add(i);
      } finally {
        if (!requestStop.isCompleted) requestStop.complete();
      }
    }
    result.paused = stop.isCompleted;
    return result;
  }
}
