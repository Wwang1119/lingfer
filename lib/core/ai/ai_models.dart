import 'dart:convert';

import 'package:flutter/foundation.dart';

import '../../app/strings.dart';
import '../errors/app_error.dart';

@immutable
class SenseResult {
  const SenseResult({
    required this.senseZh,
    required this.pos,
    this.note,
  });

  factory SenseResult.fromJson(Map<String, dynamic> json) {
    final rawNote = (json['note'] as String?)?.trim();
    final clippedNote = (rawNote != null && rawNote.runes.length > 25)
        ? String.fromCharCodes(rawNote.runes.take(25))
        : rawNote;
    return SenseResult(
      senseZh: (json['sense_zh'] as String? ?? '').trim(),
      pos: (json['pos'] as String? ?? '').trim(),
      note: (clippedNote != null && clippedNote.isNotEmpty) ? clippedNote : null,
    );
  }

  final String senseZh;
  final String pos;
  final String? note;

  Map<String, dynamic> toJson() => <String, dynamic>{
        'sense_zh': senseZh,
        'pos': pos,
        if (note != null && note!.isNotEmpty) 'note': note,
      };
}

Map<String, dynamic>? extractOpenAiChoiceJson(Object? decoded) {
  if (decoded is! Map<String, dynamic>) return null;
  final choices = decoded['choices'];
  if (choices is! List || choices.isEmpty) return null;
  final first = choices.first;
  if (first is! Map<String, dynamic>) return null;
  final msg = first['message'];
  if (msg is! Map<String, dynamic>) return null;
  final content = msg['content'];
  if (content is! String || content.trim().isEmpty) return null;
  final inner = jsonDecode(content);
  return inner is Map<String, dynamic> ? inner : null;
}

LingferError mapAiHttpStatusError(int statusCode) {
  switch (statusCode) {
    case 401:
      return const LingferError(
        kind: LingferErrorKind.unauthorized,
        userMessage: 'AI 服务访问凭证无效，请检查代理配置。',
      );
    case 429:
      return const LingferError(
        kind: LingferErrorKind.rateLimited,
        userMessage: '今日免费 AI 额度已用完，词典释义仍可离线使用。',
      );
    case 503:
      return const LingferError(
        kind: LingferErrorKind.budgetExceeded,
        userMessage: '今日公共 AI 服务预算已达上限，请明天再试。',
      );
    case 502:
    default:
      return const LingferError(
        kind: LingferErrorKind.upstreamFailure,
        userMessage: LingferStrings.contextSenseUnavailable,
      );
  }
}
