import 'dart:convert';

import 'package:crypto/crypto.dart';

typedef SyncMap = Map<String, dynamic>;

class SyncFailure implements Exception {
  const SyncFailure(this.code, this.message);
  final String code;
  final String message;

  static const malformed = SyncFailure(
    'malformed',
    '无法核对同步数据。已保留本机记录，请检查版本后重试。',
  );
  static const changed = SyncFailure(
    'generation_changed',
    '云端副本已变更，已暂停发送。请先导出本机记录，再决定是否重新合并。',
  );
  static const stopped = SyncFailure('cancelled', '同步已停止，本机记录仍保留。');
  static const unauthorized = SyncFailure(
    'unauthorized',
    '登录状态已变化，请重新登录并确认同步。',
  );

  @override
  String toString() => 'SyncFailure($code)';
}

String syncDigest(String text) => sha256.convert(utf8.encode(text)).toString();
String profileDigest(String origin, String owner) =>
    syncDigest(jsonEncode([origin, owner]));

/// Keys and versioned wire data intentionally exclude local IDs, paths, titles,
/// full lookup histories, secrets and AI cache rows.
abstract final class SyncKeys {
  static final hash = RegExp(r'^[a-f0-9]{64}$');
  static final epoch = RegExp(r'^[a-f0-9]{32}$');
  static final lemma = RegExp(r"^[a-z]+(?:['-][a-z]+)*$");
  static final surface = RegExp(r"^[a-zA-Z]+(?:['’-][a-zA-Z]+)*$");
  static final position = RegExp(
    r'^(?:catalog:[a-z0-9-]{1,60}:|file:)[0-9a-f]{64}$',
  );

  static String? word(String raw) {
    final value = raw.trim().toLowerCase().replaceAll('’', "'");
    return value.length <= 96 && lemma.hasMatch(value) ? 'en:$value' : null;
  }

  static String example(
    String word,
    String? source,
    int? paragraph,
    String sentence,
  ) => '$word@${syncDigest(jsonEncode([word, source, paragraph, sentence]))}';

  static bool valid(String kind, String key) {
    if (kind == 'position') return position.hasMatch(key);
    if (!key.startsWith('en:')) return false;
    if (kind == 'word') return word(key.substring(3)) == key;
    final parts = key.split('@');
    return kind == 'example' &&
        parts.length == 2 &&
        valid('word', parts.first) &&
        hash.hasMatch(parts.last);
  }
}

class SyncOptions {
  const SyncOptions({this.examples = false, this.positions = false});
  final bool examples;
  final bool positions;

  bool allows(String kind) =>
      kind == 'word' ||
      kind == 'example' && examples ||
      kind == 'position' && positions;
  SyncMap toJson() => {'examples': examples, 'positions': positions};

  @override
  bool operator ==(Object other) =>
      other is SyncOptions &&
      other.examples == examples &&
      other.positions == positions;
  @override
  int get hashCode => Object.hash(examples, positions);
}

class SyncGrant {
  const SyncGrant({
    required this.generation,
    required this.enabled,
    required this.options,
  });
  final String? generation;
  final bool enabled;
  final SyncOptions options;

  factory SyncGrant.fromJson(SyncMap data) {
    final generation = data['generation'];
    if (!data.containsKey('generation') ||
        generation != null &&
            (generation is! String || !SyncKeys.epoch.hasMatch(generation)) ||
        data['enabled'] is! bool ||
        data['examples'] is! bool ||
        data['positions'] is! bool ||
        generation == null && data['enabled'] == true) {
      throw SyncFailure.malformed;
    }
    return SyncGrant(
      generation: generation as String?,
      enabled: data['enabled'] as bool,
      options: SyncOptions(
        examples: data['examples'] as bool,
        positions: data['positions'] as bool,
      ),
    );
  }
}

class LearningCounts {
  const LearningCounts({
    required this.words,
    required this.reviews,
    required this.examples,
    required this.positions,
    required this.books,
  });
  final int words;
  final int reviews;
  final int examples;
  final int positions;
  final int books;
}

class SyncSummary {
  const SyncSummary({
    required this.generation,
    required this.enabled,
    required this.options,
    required this.pending,
    required this.conflicts,
    required this.held,
    required this.positions,
    required this.skipped,
    required this.lastSuccess,
    required this.cursor,
  });
  final String? generation;
  final bool enabled;
  final SyncOptions options;
  final int pending;
  final int held;
  final int conflicts;
  final int positions;
  final int skipped;
  final DateTime? lastSuccess;
  final String cursor;
}

class SyncOperation {
  const SyncOperation({
    required this.id,
    required this.key,
    required this.kind,
    required this.base,
    required this.action,
    required this.payload,
  });
  final String id;
  final String kind;
  final String key;
  final int base;
  final String action;
  final SyncMap? payload;
  SyncMap toJson() => {
    'op_id': id,
    'kind': kind,
    'key': key,
    'base': base,
    'action': action,
    'payload': payload,
  };
}

class SyncSnapshot {
  const SyncSnapshot({
    required this.kind,
    required this.key,
    required this.revision,
    required this.sequence,
    required this.action,
    required this.payload,
  });
  final String key;
  final String kind;
  final int revision;
  final int sequence;
  final String action;
  final SyncMap? payload;

  factory SyncSnapshot.parse(Object? value) {
    if (value is! SyncMap ||
        value['kind'] is! String ||
        value['key'] is! String ||
        value['last_action'] is! String ||
        !value.containsKey('payload') ||
        !SyncKeys.valid(value['kind'] as String, value['key'] as String) ||
        !_count(value['revision'], min: 1) ||
        !_count(value['sequence'], min: 1)) {
      throw SyncFailure.malformed;
    }
    final key = value['key'] as String,
        kind = value['kind'] as String,
        action = value['last_action'] as String;
    final payload = value['payload'];
    if (!const {'put', 'resolve', 'delete'}.contains(action) &&
            !(kind == 'word' &&
                const {
                  'observe',
                  'review',
                  'manual',
                  'reset',
                }.contains(action)) ||
        (payload == null) != (action == 'delete') ||
        payload != null &&
            (payload is! SyncMap || !validPayload(kind, key, payload))) {
      throw SyncFailure.malformed;
    }
    return SyncSnapshot(
      kind: kind,
      key: key,
      revision: value['revision'] as int,
      sequence: value['sequence'] as int,
      action: action,
      payload: payload as SyncMap?,
    );
  }

  SyncMap toJson() => {
    'kind': kind,
    'key': key,
    'revision': revision,
    'sequence': sequence,
    'last_action': action,
    'payload': payload,
  };
}

bool _count(Object? n, {int min = 0, int max = 9007199254740991}) =>
    n is int && n >= min && n <= max;
bool _field(Object? v, int max, {bool blank = false}) =>
    v is String &&
    (blank || v.trim().isNotEmpty) &&
    v.runes.length <= max &&
    !RegExp(r'[\x00-\x08\x0b\x0c\x0e-\x1f]').hasMatch(v);
bool _date(Object? v) {
  if (v is! String || !RegExp(r'^\d{4}-\d\d-\d\d$').hasMatch(v)) return false;
  final date = DateTime.tryParse('${v}T00:00:00Z');
  return date != null && date.year > 0 && date.toIso8601String().startsWith(v);
}

bool _only(SyncMap data, Set<String> fields) =>
    data.length == fields.length && data.keys.every(fields.contains);

bool validPayload(String kind, String key, SyncMap data) {
  if (!SyncKeys.valid(kind, key)) return false;
  if (kind == 'word') {
    if (!_only(data, const {
          'surface',
          'origin',
          'state',
          'days',
          'lapses',
          'review',
        }) ||
        !_field(data['surface'], 96) ||
        !SyncKeys.surface.hasMatch(data['surface'] as String) ||
        !const {'learning', 'known', 'mastered'}.contains(data['state']) ||
        !const {'manual', 'algorithm', 'unknown'}.contains(data['origin']) ||
        !_count(data['lapses'], max: 1000000)) {
      return false;
    }
    final days = data['days'];
    if (days is! List || days.length > 31 || !days.every(_date)) return false;
    for (var i = 1; i < days.length; i++) {
      if ((days[i - 1] as String).compareTo(days[i] as String) >= 0) {
        return false;
      }
    }
    final review = data['review'];
    if (review == null) return true;
    if (data['state'] == 'known' ||
        review is! SyncMap ||
        !_only(review, const {
          'rule',
          'due',
          'last',
          'ease',
          'interval',
          'repetitions',
          'outcome',
          'day',
          'offset',
        })) {
      return false;
    }
    final ease = review['ease'];
    return review['rule'] == 1 &&
        _count(review['due'], max: 253402300799) &&
        _count(review['interval'], max: 365000) &&
        _count(review['repetitions'], max: 1000000) &&
        _count(review['offset'], min: -840, max: 840) &&
        ease is num &&
        ease >= 1 &&
        ease <= 10 &&
        const {'none', 'remembered', 'forgot'}.contains(review['outcome']) &&
        (review['last'] == null
            ? review['day'] == null
            : _count(review['last'], max: 253402300799) &&
                  _date(review['day']));
  }
  if (kind == 'example') {
    if (!_only(data, const {
          'word',
          'surface',
          'sentence',
          'sense',
          'origin',
          'source',
          'paragraph',
        }) ||
        !_field(data['surface'], 96) ||
        !_field(data['sentence'], 2048) ||
        !_field(data['sense'], 512, blank: true) ||
        !const {'none', 'ai', 'dictionary', 'user'}.contains(data['origin']) ||
        data['word'] != key.split('@').first ||
        data['paragraph'] != null &&
            !_count(data['paragraph'], max: 100000000) ||
        data['source'] != null &&
            (data['source'] is! String ||
                !SyncKeys.position.hasMatch(data['source'] as String))) {
      return false;
    }
    return SyncKeys.example(
          data['word'] as String,
          data['source'] as String?,
          data['paragraph'] as int?,
          data['sentence'] as String,
        ) ==
        key;
  }
  if (!_only(data, const {
    'parser',
    'section',
    'paragraph',
    'offset',
    'anchor',
    'page',
    'fraction',
  })) {
    return false;
  }
  final fraction = data['fraction'];
  return data['parser'] == 1 &&
      _count(data['section'], max: 1000000) &&
      _count(data['paragraph'], max: 100000000) &&
      _count(data['offset'], max: 10000000) &&
      data['anchor'] is String &&
      SyncKeys.hash.hasMatch(data['anchor'] as String) &&
      (data['page'] == null
          ? fraction == null
          : _count(data['page'], max: 1000000) &&
                fraction is num &&
                fraction >= 0 &&
                fraction <= 1);
}

class SyncAck {
  const SyncAck(
    this.operation,
    this.status,
    this.revision,
    this.sequence,
    this.current,
  );
  final SyncOperation operation;
  final String status;
  final int revision;
  final int sequence;
  final SyncSnapshot? current;
}

typedef SyncPage = ({String cursor, bool more, List<SyncSnapshot> changes});
