import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';

import '../../app/strings.dart';
import '../errors/app_error.dart';
import 'ai_dev_channel.dart';

LingferError mapAiTransportException(Object err, String fallbackMessage) {
  if (err is LingferError) return err;
  if (err is SocketException) {
    return LingferError(
      kind: LingferErrorKind.offline,
      userMessage: '当前处于离线状态，暂时无法连接 AI 服务。',
      cause: err,
    );
  }
  if (err is TimeoutException) {
    return LingferError(
      kind: LingferErrorKind.offline,
      userMessage: 'AI 服务响应超时，请稍后重试。',
      cause: err,
    );
  }
  return LingferError(
    kind: LingferErrorKind.upstreamFailure,
    userMessage: fallbackMessage,
    cause: err,
  );
}

Map<String, String> normalizeParagraphSenseResponse(
  Map<String, dynamic> jsonMap,
) {
  final rawMap = jsonMap['senses'] is Map<String, dynamic>
      ? jsonMap['senses'] as Map<String, dynamic>
      : jsonMap;
  final out = <String, String>{};
  for (final entry in rawMap.entries) {
    final val = entry.value;
    if (val is String && val.trim().isNotEmpty) {
      final runes = val.trim().runes.toList(growable: false);
      out[entry.key.toLowerCase().trim()] = runes.length <= 5
          ? val.trim()
          : String.fromCharCodes(runes.sublist(0, 5));
    }
  }
  return out;
}

class BuiltAiHttpSpec {
  const BuiltAiHttpSpec({
    required this.uri,
    required this.headers,
    required this.body,
    required this.useDirectDev,
  });

  final Uri uri;
  final Map<String, String> headers;
  final String body;
  final bool useDirectDev;
}

BuiltAiHttpSpec buildAiHttpSpec({
  required bool isConfigured,
  required String proxyUrl,
  required String appSecret,
  required String installId,
  required String devApiKey,
  required String devGateway,
  required String task,
  required String promptVersion,
  required Map<String, dynamic> input,
  String? customUserContent,
  bool stream = false,
}) {
  final useDirectDev =
      !isConfigured && kEnableDevAiChannel && devApiKey.isNotEmpty;
  final uri = Uri.parse(
    useDirectDev
        ? (devGateway.isNotEmpty
            ? devGateway
            : 'https://api.deepseek.com/chat/completions')
        : proxyUrl,
  );
  final userContent = customUserContent ?? jsonEncode(input);
  final body = useDirectDev
      ? jsonEncode(<String, dynamic>{
          'model': 'deepseek-chat',
          'temperature': 0.2,
          'response_format': const <String, String>{'type': 'json_object'},
          if (stream) 'stream': true,
          if (stream)
            'stream_options': const <String, bool>{'include_usage': true},
          'messages': <Map<String, String>>[
            <String, String>{
              'role': 'system',
              'content': DebugAiCredentialStore.systemPromptForTask(task),
            },
            <String, String>{'role': 'user', 'content': userContent},
          ],
        })
      : jsonEncode(<String, dynamic>{
          'task': task,
          'promptVersion': promptVersion,
          if (stream) 'stream': true,
          'input': input,
        });
  final headers = useDirectDev
      ? <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer $devApiKey',
        }
      : <String, String>{
          'Content-Type': 'application/json',
          'X-App-Secret': appSecret,
          'X-Install-Id': installId,
        };
  return BuiltAiHttpSpec(
    uri: uri,
    headers: headers,
    body: body,
    useDirectDev: useDirectDev,
  );
}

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
