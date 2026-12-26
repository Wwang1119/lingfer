import 'package:flutter/foundation.dart';

import '../../../core/db/vocab_dao.dart';
import '../../lexicon/domain/adaptive_gloss_planner.dart';
import '../../lexicon/domain/lexicon_models.dart';

/// Returning null turns off personalization without touching the dictionary
/// or the profile database. Settings are sampled for each window refresh.
typedef ReadingSignalOptions = ({DateTime now, LexiconDataSource? lexicon});
typedef ReadingSignalSource = ReadingSignalOptions? Function();

/// Bounded to one text window, PDF viewport or book excerpt. The same
/// candidates can be used again after a lookup, review or study-day change.
final class ReadingSignals {
  ReadingSignals(this._dao, {ReadingSignalSource? source})
    : _source = source ?? _defaults;

  static ReadingSignalOptions _defaults() =>
      (now: DateTime.now(), lexicon: null);

  final VocabDao? _dao;
  final ReadingSignalSource _source;
  List<String> _texts = const [];
  LexiconDataSource? _dictionary;
  Set<String>? _candidates;
  Map<String, AdaptiveWordSignal> _value = const {};
  Map<String, AdaptiveWordSignal> get value => _value;

  int _epoch = 0;
  bool _disposed = false;

  Future<bool> replace(Iterable<String> texts, {bool force = false}) {
    if (_disposed) return Future.value(false);
    final next = texts.toList(growable: false);
    if (!listEquals(_texts, next)) {
      _texts = next;
      _candidates = null;
    } else if (!force && _candidates != null) {
      return Future.value(false);
    }
    return refresh();
  }

  Future<bool> refresh() async {
    if (_disposed) return false;
    final epoch = ++_epoch;
    final dao = _dao;
    final options = _source();
    if (dao == null || options == null || _texts.isEmpty) {
      _candidates = null;
      _dictionary = null;
      return _accept(const {});
    }
    final sameWindow =
        _candidates != null && identical(_dictionary, options.lexicon);
    try {
      if (!sameWindow) {
        _dictionary = options.lexicon;
        _candidates = extractWindowCandidateLemmasFromTexts(
          _texts,
          lexicon: options.lexicon,
        );
      }
      final next = await dao.getAdaptiveSignalsForLemmasBatch(
        _candidates!,
        asOf: options.now,
      );
      if (_disposed || epoch != _epoch) return false;
      return _accept(next);
    } catch (_) {
      // Optional hints must not make an otherwise readable book unavailable.
      if (_disposed || epoch != _epoch) return false;
      _candidates = null;
      return sameWindow ? false : _accept(const {});
    }
  }

  bool _accept(Map<String, AdaptiveWordSignal> next) {
    if (mapEquals(_value, next)) return false;
    _value = Map.unmodifiable(next);
    return true;
  }

  void clear() {
    _epoch++;
    _texts = const [];
    _candidates = null;
    _dictionary = null;
    _value = const {};
  }

  void dispose() {
    _disposed = true;
    clear();
  }
}
