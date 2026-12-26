import 'dart:async';

typedef _PageTask = ({int page, int? layoutEpoch});

/// Bound the number of requests submitted to the shared native renderer and
/// text workers. A fling should not leave a long FIFO of pages behind it.
/// The platform can finish active work. Only the latest window can queue more.
final class PdfPageQueue {
  static const int concurrency = 2;
  final _running = <_PageTask>{};
  final _waiting = <_PageTask, Future<void> Function()>{};
  int _first = -1, _last = -1;
  bool _disposed = false;

  bool visible(int page) => page >= _first && page <= _last;
  bool accepts(int page) =>
      !_disposed && (_first < 0 || (page >= _first - 1 && page <= _last + 1));

  void display(int first, int last) {
    if (_disposed || (_first == first && _last == last)) return;
    _first = first;
    _last = last;
    _waiting.removeWhere((task, _) => !accepts(task.page));
  }

  void resetLanguage() {
    _waiting.removeWhere((task, _) => task.layoutEpoch != null);
  }

  void schedule(int page, Future<void> Function() load, {int? layoutEpoch}) {
    if (!accepts(page)) return;
    final task = (page: page, layoutEpoch: layoutEpoch);
    if (_running.contains(task)) return;
    _waiting[task] = load;
    _pump();
  }

  // Visible rasters, visible text, then the two adjacent pages.
  int _priority(_PageTask task) =>
      (visible(task.page) ? 0 : 2) + (task.layoutEpoch == null ? 0 : 1);

  void _pump() {
    while (!_disposed && _running.length < concurrency && _waiting.isNotEmpty) {
      final task = _waiting.keys.reduce(
        (a, b) => _priority(a) <= _priority(b) ? a : b,
      );
      final load = _waiting.remove(task)!;
      _running.add(task);
      unawaited(_run(task, load));
    }
  }

  Future<void> _run(_PageTask task, Future<void> Function() load) async {
    try {
      await load();
    } finally {
      _running.remove(task);
      _pump();
    }
  }

  void dispose() {
    _disposed = true;
    _waiting.clear();
  }
}
