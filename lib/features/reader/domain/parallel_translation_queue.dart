import 'dart:collection';

import '../../../core/ai/ai_client.dart';
import '../../../core/db/app_database.dart';
import '../../../core/errors/app_error.dart';
import '../../../app/strings.dart';
import '../ui/reflow_paragraph_viewport.dart';

/// Sequential translation prefetch queue with strict concurrency cap = 2
/// for `ReadingMode.parallel` (`Stage G1`, Section 2.3).
class ParallelTranslationQueue {
  ParallelTranslationQueue({required AiClient aiClient}) : _aiClient = aiClient;

  final AiClient _aiClient;
  static const int maxConcurrency = 2;

  final Queue<Paragraph> _pending = Queue<Paragraph>();
  final Set<String> _queuedOrDoneIds = <String>{};
  int _inFlight = 0;
  bool _disposed = false;

  void dispose() {
    _disposed = true;
    _pending.clear();
  }

  void clearPending() {
    for (final p in _pending) {
      _queuedOrDoneIds.remove(p.id);
    }
    _pending.clear();
  }

  void enqueueVisible(
    List<Paragraph> orderedVisible, {
    required Map<String, ParagraphTxState> targetMap,
    required void Function() onChanged,
  }) {
    if (_disposed) return;
    for (final para in orderedVisible) {
      if (para.content.trim().isEmpty) continue;
      if (targetMap.containsKey(para.id) ||
          _queuedOrDoneIds.contains(para.id)) {
        continue;
      }
      _queuedOrDoneIds.add(para.id);
      _pending.addLast(para);
    }
    _pump(targetMap: targetMap, onChanged: onChanged);
  }

  void _pump({
    required Map<String, ParagraphTxState> targetMap,
    required void Function() onChanged,
  }) {
    while (!_disposed && _inFlight < maxConcurrency && _pending.isNotEmpty) {
      final next = _pending.removeFirst();
      _inFlight += 1;
      targetMap[next.id] = const ParagraphTxState(isLoading: true);
      onChanged();

      () async {
        try {
          if (!(await _aiClient.hasActiveEndpoint())) {
            if (!_disposed) {
              targetMap.remove(next.id);
              _queuedOrDoneIds.remove(next.id);
              clearPending();
            }
            return;
          }
          final zh = await _aiClient.translate(text: next.content);
          if (!_disposed) {
            targetMap[next.id] = ParagraphTxState(text: zh);
          }
        } on LingferError catch (err) {
          if (!_disposed) {
            targetMap[next.id] = ParagraphTxState(error: err.userMessage);
          }
        } catch (_) {
          if (!_disposed) {
            targetMap[next.id] = const ParagraphTxState(
              error: LingferStrings.paragraphTranslationFailed,
            );
          }
        } finally {
          _inFlight -= 1;
          if (!_disposed) {
            onChanged();
            _pump(targetMap: targetMap, onChanged: onChanged);
          }
        }
      }();
    }
  }
}
