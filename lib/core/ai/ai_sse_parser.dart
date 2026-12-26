import 'dart:convert';

import 'package:flutter/foundation.dart';

@immutable
class PassageKeyPoint {
  const PassageKeyPoint({required this.span, required this.explanation});

  factory PassageKeyPoint.fromJson(Map<String, dynamic> json) {
    return PassageKeyPoint(
      span: (json['span'] as String? ?? '').trim(),
      explanation: (json['explanation'] as String? ?? '').trim(),
    );
  }

  final String span;
  final String explanation;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'span': span,
    'explanation': explanation,
  };
}

@immutable
class PassageExplainResult {
  const PassageExplainResult({
    required this.coreMeaning,
    required this.roleInContext,
    this.keyPoints = const <PassageKeyPoint>[],
  });

  factory PassageExplainResult.fromJson(Map<String, dynamic> json) {
    final rawPts = json['key_points'];
    final points = <PassageKeyPoint>[];
    if (rawPts is List) {
      for (final item in rawPts) {
        if (item is Map<String, dynamic>) {
          final pt = PassageKeyPoint.fromJson(item);
          if (pt.span.isNotEmpty && pt.explanation.isNotEmpty) {
            points.add(pt);
            if (points.length >= 2) break;
          }
        }
      }
    }
    return PassageExplainResult(
      coreMeaning: (json['core_meaning'] as String? ?? '').trim(),
      roleInContext: (json['role_in_context'] as String? ?? '').trim(),
      keyPoints: points,
    );
  }

  final String coreMeaning;
  final String roleInContext;
  final List<PassageKeyPoint> keyPoints;

  bool get hasAnyContent =>
      coreMeaning.isNotEmpty ||
      roleInContext.isNotEmpty ||
      keyPoints.isNotEmpty;

  Map<String, dynamic> toJson() => <String, dynamic>{
    'core_meaning': coreMeaning,
    'role_in_context': roleInContext,
    'key_points': keyPoints.map((p) => p.toJson()).toList(growable: false),
  };
}

@immutable
class AiUsageMetrics {
  const AiUsageMetrics({
    required this.promptTokens,
    required this.promptCacheHitTokens,
    required this.completionTokens,
  });

  factory AiUsageMetrics.fromJson(Map<String, dynamic> json) {
    return AiUsageMetrics(
      promptTokens: (json['prompt_tokens'] as num?)?.toInt() ?? 0,
      promptCacheHitTokens:
          (json['prompt_cache_hit_tokens'] as num?)?.toInt() ?? 0,
      completionTokens: (json['completion_tokens'] as num?)?.toInt() ?? 0,
    );
  }

  final int promptTokens;
  final int promptCacheHitTokens;
  final int completionTokens;
}

@immutable
class ComprehensionStreamSnapshot<T> {
  const ComprehensionStreamSnapshot({
    required this.value,
    required this.isDone,
    this.fromCache = false,
    this.usage,
  });

  final T value;
  final bool isDone;
  final bool fromCache;
  final AiUsageMetrics? usage;
}

class ParsedSseFrame {
  const ParsedSseFrame({this.delta, this.usage, this.isDone = false});

  final String? delta;
  final AiUsageMetrics? usage;
  final bool isDone;
}

/// Pure non-HTTP SSE line & incremental JSON string extractor (`Stage G3`).
abstract final class AiSseJsonExtractor {
  static ParsedSseFrame? parseSseLine(String rawLine) {
    final trimmed = rawLine.trim();
    if (!trimmed.startsWith('data:')) return null;
    final payload = trimmed.substring(5).trim();
    if (payload.isEmpty) return null;
    if (payload == '[DONE]') {
      return const ParsedSseFrame(isDone: true);
    }
    try {
      final map = jsonDecode(payload);
      if (map is! Map<String, dynamic> || map['error'] != null) {
        throw const FormatException('Invalid streaming result');
      }
      // 1. Lingfer proxy SSE frame: `{"delta":"..."}` or `{"usage":{...}}`
      if (map['delta'] is String) {
        return ParsedSseFrame(delta: map['delta'] as String);
      }
      // 2. Direct OpenAI/DeepSeek SSE frame: `{"choices":[{"delta":{"content":"..."}}], "usage":{...}}`
      String? delta;
      final choices = map['choices'];
      if (choices is List && choices.isNotEmpty) {
        final first = choices.first;
        if (first is Map<String, dynamic>) {
          final finish = first['finish_reason'];
          if (finish != null && finish != 'stop') {
            throw const FormatException('Incomplete streaming result');
          }
          final d = first['delta'];
          if (d is Map<String, dynamic> && d['content'] is String) {
            delta = d['content'] as String;
          }
        }
      }
      AiUsageMetrics? usage;
      if (map['usage'] is Map<String, dynamic>) {
        usage = AiUsageMetrics.fromJson(map['usage'] as Map<String, dynamic>);
      }
      if (delta != null || usage != null) {
        return ParsedSseFrame(delta: delta, usage: usage);
      }
    } on FormatException {
      rethrow;
    } catch (_) {
      throw const FormatException('Malformed streaming frame');
    }
    return null;
  }

  static String extractLiveTranslation(String partialJson) {
    return _extractPartialJsonStringValue(partialJson, 'translation_zh') ?? '';
  }

  static Stream<ComprehensionStreamSnapshot<String>> mapTranslationSnapshots(
    Stream<ComprehensionStreamSnapshot<String>> rawStream,
  ) async* {
    await for (final snap in rawStream) {
      if (snap.isDone) {
        final decoded = jsonDecode(snap.value) as Map<String, dynamic>;
        yield ComprehensionStreamSnapshot<String>(
          value: (decoded['translation_zh'] as String? ?? '').trim(),
          isDone: true,
          fromCache: snap.fromCache,
          usage: snap.usage,
        );
      } else {
        final text = extractLiveTranslation(snap.value);
        if (text.isNotEmpty || snap.isDone) {
          yield ComprehensionStreamSnapshot<String>(
            value: text,
            isDone: snap.isDone,
            usage: snap.usage,
          );
        }
      }
    }
  }

  static Stream<ComprehensionStreamSnapshot<PassageExplainResult>>
  mapExplainSnapshots(
    Stream<ComprehensionStreamSnapshot<String>> rawStream,
  ) async* {
    await for (final snap in rawStream) {
      if (snap.isDone) {
        final decoded = jsonDecode(snap.value) as Map<String, dynamic>;
        yield ComprehensionStreamSnapshot<PassageExplainResult>(
          value: PassageExplainResult.fromJson(decoded),
          isDone: true,
          fromCache: snap.fromCache,
          usage: snap.usage,
        );
      } else {
        final partial = extractLiveExplain(snap.value);
        if (partial.hasAnyContent || snap.isDone) {
          yield ComprehensionStreamSnapshot<PassageExplainResult>(
            value: partial,
            isDone: snap.isDone,
            usage: snap.usage,
          );
        }
      }
    }
  }

  static PassageExplainResult extractLiveExplain(String partialJson) {
    try {
      final full = jsonDecode(partialJson);
      if (full is Map<String, dynamic>) {
        return PassageExplainResult.fromJson(full);
      }
    } catch (_) {
      // Incremental partial parse while stream is still arriving
    }
    final core =
        _extractPartialJsonStringValue(partialJson, 'core_meaning') ?? '';
    final role =
        _extractPartialJsonStringValue(partialJson, 'role_in_context') ?? '';
    final points = _extractPartialKeyPoints(partialJson);
    return PassageExplainResult(
      coreMeaning: core,
      roleInContext: role,
      keyPoints: points,
    );
  }

  static List<PassageKeyPoint> _extractPartialKeyPoints(String raw) {
    final keyIdx = raw.indexOf('"key_points"');
    if (keyIdx < 0) return const <PassageKeyPoint>[];
    final tail = raw.substring(keyIdx);
    final points = <PassageKeyPoint>[];
    var searchFrom = 0;
    while (points.length < 2) {
      final spanPos = tail.indexOf('"span"', searchFrom);
      if (spanPos < 0) break;
      final sub = tail.substring(spanPos);
      final span = _extractPartialJsonStringValue(sub, 'span') ?? '';
      final expPos = sub.indexOf('"explanation"');
      final explanation = expPos >= 0
          ? (_extractPartialJsonStringValue(
                  sub.substring(expPos),
                  'explanation',
                ) ??
                '')
          : '';
      if (span.isNotEmpty && explanation.isNotEmpty) {
        points.add(PassageKeyPoint(span: span, explanation: explanation));
      }
      searchFrom = spanPos + 6;
    }
    return points;
  }

  static String? _extractPartialJsonStringValue(String src, String fieldName) {
    final token = '"$fieldName"';
    final keyPos = src.indexOf(token);
    if (keyPos < 0) return null;
    var i = keyPos + token.length;
    while (i < src.length &&
        (src[i] == ' ' || src[i] == '\t' || src[i] == '\n' || src[i] == '\r')) {
      i++;
    }
    if (i >= src.length || src[i] != ':') return null;
    i++;
    while (i < src.length &&
        (src[i] == ' ' || src[i] == '\t' || src[i] == '\n' || src[i] == '\r')) {
      i++;
    }
    if (i >= src.length || src[i] != '"') return null;
    i++;
    final buf = StringBuffer();
    while (i < src.length) {
      final ch = src[i];
      if (ch == '"') break;
      if (ch == r'\') {
        if (i + 1 >= src.length) break;
        final next = src[i + 1];
        switch (next) {
          case 'n':
            buf.write('\n');
            i += 2;
          case 't':
            buf.write('\t');
            i += 2;
          case 'r':
            i += 2;
          case '"':
          case r'\':
          case '/':
            buf.write(next);
            i += 2;
          case 'u':
            if (i + 5 < src.length) {
              final hex = int.tryParse(src.substring(i + 2, i + 6), radix: 16);
              if (hex != null) buf.writeCharCode(hex);
              i += 6;
            } else {
              return buf.toString();
            }
          default:
            buf.write(next);
            i += 2;
        }
      } else {
        buf.write(ch);
        i++;
      }
    }
    return buf.toString();
  }
}
