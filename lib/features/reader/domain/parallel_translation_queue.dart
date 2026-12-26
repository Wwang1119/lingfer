import 'dart:async';

import '../../../core/ai/ai_client.dart';
import '../../../core/db/app_database.dart';
import '../../../core/errors/app_error.dart';
import '../../../app/strings.dart';
import 'paragraph_translation.dart';

/// Only the latest visible set may schedule new work. Old completions must
/// never re-open a collapsed paragraph or replace the user's manual retry.
class ParallelTranslationQueue {
  ParallelTranslationQueue({required AiClient aiClient})
    : _aiClient = aiClient {
    _aiClient.consentRevision.addListener(clearPending);
  }
  final AiClient _aiClient;
  static const int maxConcurrency = 2;
  final _pending = <String, _TranslationJob>{};
  final _running = <String, _TranslationJob>{};
  bool _disposed = false;
  int _inFlight = 0;
  final _collapsed = <String>{};

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    _aiClient.consentRevision.removeListener(clearPending);
    clearPending();
  }

  void clearPending() {
    _pending.clear();
    _collapsed.clear();
    for (final job in _running.values) {
      job.cancel();
    }
    _running.clear();
  }

  void collapse(String id) {
    _collapsed.add(id);
    cancel(id);
  }

  void cancel(String id) {
    _pending.remove(id);
    _running.remove(id)?.cancel();
  }

  void enqueueVisible(
    List<Paragraph> orderedVisible, {
    required Map<String, ParagraphTxState> targetMap,
    required void Function() onChanged,
  }) {
    if (_disposed) return;
    _pending.clear();
    final visible = orderedVisible.map((p) => p.id).toSet();
    _collapsed.retainAll(visible);
    for (final id in _running.keys.toList()) {
      if (!visible.contains(id)) cancel(id);
    }
    for (final p in orderedVisible) {
      if (_collapsed.contains(p.id) ||
          p.content.trim().isEmpty ||
          targetMap.containsKey(p.id) ||
          _running.containsKey(p.id)) {
        continue;
      }
      _pending[p.id] = _TranslationJob(p, targetMap, onChanged);
    }
    _pump();
  }

  void _pump() {
    while (!_disposed && _inFlight < maxConcurrency && _pending.isNotEmpty) {
      final job = _pending.remove(_pending.keys.first)!;
      if (job.map.containsKey(job.id)) continue;
      _inFlight++;
      _running[job.id] = job;
      job.map[job.id] = job.placeholder;
      job.onChanged();
      unawaited(_run(job));
    }
  }

  Future<void> _run(_TranslationJob job) async {
    try {
      final text = await _aiClient.translate(
        text: job.paragraph.content,
        cancellation: job.cancellation,
      );
      job.finish(ParagraphTxState(text: text));
    } on LingferError catch (error) {
      if (!job.ownsPlaceholder) return;
      if (error.kind == LingferErrorKind.unconfiguredAi ||
          error.kind == LingferErrorKind.rateLimited ||
          error.kind == LingferErrorKind.budgetExceeded ||
          error.kind == LingferErrorKind.offline) {
        // Display one actionable message rather than a stack of identical
        // error blocks or a burst of requests after a known outage.
        _pending.clear();
        for (final other in _running.values) {
          if (other != job) other.cancel();
        }
      }
      job.finish(ParagraphTxState.failure(error));
    } catch (_) {
      job.finish(
        const ParagraphTxState(
          error: LingferStrings.paragraphTranslationFailed,
        ),
      );
    } finally {
      _inFlight--;
      if (identical(_running[job.id], job)) _running.remove(job.id);
      if (!_disposed) {
        if (!job.cancellation.isCancelled) job.onChanged();
        _pump();
      }
    }
  }
}

class _TranslationJob {
  _TranslationJob(this.paragraph, this.map, this.onChanged);
  final Paragraph paragraph;
  final Map<String, ParagraphTxState> map;
  final void Function() onChanged;
  final cancellation = AiCancellation();
  final placeholder = ParagraphTxState.loading();
  String get id => paragraph.id;
  bool get ownsPlaceholder =>
      identical(map[id], placeholder) && !cancellation.isCancelled;
  void cancel() {
    if (ownsPlaceholder) map.remove(id);
    cancellation.cancel();
  }

  void finish(ParagraphTxState state) {
    if (ownsPlaceholder) map[id] = state;
  }
}
