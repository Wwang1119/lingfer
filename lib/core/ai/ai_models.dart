import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;

import '../../app/ai_status_strings.dart';
import '../../app/strings.dart';
import '../errors/app_error.dart';
import 'ai_dev_channel.dart';

LingferError mapAiTransportException(Object err, String fallbackMessage) {
  if (err is LingferError) return err;
  if (err is TimeoutException) {
    return LingferError(
      kind: LingferErrorKind.timeout,
      userMessage: LingferAiStatusStrings.timeout,
      cause: err,
    );
  }
  if (err is SocketException || err is http.ClientException) {
    return LingferError(
      kind: LingferErrorKind.offline,
      userMessage: LingferAiStatusStrings.offline,
      cause: err,
    );
  }
  return LingferError(
    kind: LingferErrorKind.upstreamFailure,
    userMessage: fallbackMessage,
    cause: err,
  );
}

bool isNonRetryableAiHttpStatus(int statusCode) =>
    statusCode == 400 ||
    statusCode == 401 ||
    statusCode == 403 ||
    statusCode == 408 ||
    statusCode == 413 ||
    statusCode == 415 ||
    statusCode == 422 ||
    statusCode == 429 ||
    statusCode == 503 ||
    statusCode == 504;

LingferError mapAiHttpStatusError(int statusCode, {String? responseBody}) {
  switch (statusCode) {
    case 401:
    case 403:
      return const LingferError(
        kind: LingferErrorKind.unauthorized,
        userMessage: LingferAiStatusStrings.unauthorized,
      );
    case 408:
    case 504:
      return const LingferError(
        kind: LingferErrorKind.timeout,
        userMessage: LingferAiStatusStrings.timeout,
      );
    case 422:
    case 415:
      return const LingferError(
        kind: LingferErrorKind.protocolMismatch,
        userMessage: LingferAiStatusStrings.protocolMismatch,
      );
    case 400:
      final lower = (responseBody ?? '').toLowerCase();
      if (lower.contains('messages') ||
          lower.contains('invalid task') ||
          lower.contains('unsupported stream')) {
        return const LingferError(
          kind: LingferErrorKind.protocolMismatch,
          userMessage: LingferAiStatusStrings.protocolMismatch,
        );
      }
      return const LingferError(
        kind: LingferErrorKind.upstreamFailure,
        userMessage: LingferStrings.contextSenseUnavailable,
      );
    case 429:
      return const LingferError(
        kind: LingferErrorKind.rateLimited,
        userMessage: LingferAiStatusStrings.rateLimited,
      );
    case 503:
      return const LingferError(
        kind: LingferErrorKind.budgetExceeded,
        userMessage: LingferAiStatusStrings.budgetExceeded,
      );
    case 502:
    default:
      return const LingferError(
        kind: LingferErrorKind.upstreamFailure,
        userMessage: LingferStrings.contextSenseUnavailable,
      );
  }
}

/// Validates that a finished JSON object contains the non-empty required fields
/// for [task] so truncated or malformed payloads are never cached (`AI1`).
bool isCompleteAiTaskPayload(String task, Map<String, dynamic> obj) {
  switch (task) {
    case 'sense':
      return (obj['sense_zh'] as String? ?? '').trim().isNotEmpty;
    case 'paragraph_sense':
      return normalizeParagraphSenseResponse(obj).isNotEmpty;
    case 'translate':
    case 'contextual_translate':
      return (obj['translation_zh'] as String? ?? '').trim().isNotEmpty;
    case 'ocr_cleanup':
      return (obj['text'] as String? ?? '').trim().isNotEmpty;
    case 'passage_explain':
      return (obj['core_meaning'] as String? ?? '').trim().isNotEmpty &&
          (obj['role_in_context'] as String? ?? '').trim().isNotEmpty;
    default:
      return obj.isNotEmpty;
  }
}

Map<String, dynamic>? tryDecodeCompleteCachedPayload(
  String? rawJson, {
  required String task,
}) {
  if (rawJson == null) return null;
  try {
    final decoded = jsonDecode(rawJson);
    if (decoded is Map<String, dynamic> &&
        isCompleteAiTaskPayload(task, decoded)) {
      return decoded;
    }
    return null;
  } catch (_) {
    return null;
  }
}

LingferError? buildLookupAvailabilityError({
  required String sentence,
  required bool hasEndpoint,
  required bool canEnableAliyun,
  required bool aliyunAllowed,
}) {
  if (sentence.trim().isEmpty) {
    return const LingferError(
      kind: LingferErrorKind.missingContextSentence,
      userMessage: LingferAiStatusStrings.missingSentence,
    );
  }
  if (hasEndpoint) return null;
  return LingferError(
    kind: LingferErrorKind.unconfiguredAi,
    userMessage: (canEnableAliyun && !aliyunAllowed)
        ? LingferAiStatusStrings.aliyunConsentOff
        : LingferAiStatusStrings.unconfigured,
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
    required this.expectsOpenAiEnvelope,
  });

  final Uri uri;
  final Map<String, String> headers;
  final String body;
  final bool expectsOpenAiEnvelope;
}

BuiltAiHttpSpec buildAiHttpSpec({
  required bool isConfigured,
  required String proxyUrl,
  required String appSecret,
  required String installId,
  required DevAiCredentials devCreds,
  required String task,
  required String promptVersion,
  required Map<String, dynamic> input,
  String? customUserContent,
  bool stream = false,
}) {
  final useDevOverride = !isConfigured && kEnableDevAiChannel;
  final DevGatewayProtocol mode;
  if (!useDevOverride) {
    mode = DevGatewayProtocol.v2Proxy;
  } else if (devCreds.protocol != DevGatewayProtocol.auto) {
    mode = devCreds.protocol;
  } else if (devCreds.hasProxyOverride) {
    final gw = devCreds.customGateway.trim();
    mode = gw.endsWith('/v1/ai')
        ? DevGatewayProtocol.v2Proxy
        : DevGatewayProtocol.legacyMessagesProxy;
  } else {
    mode = DevGatewayProtocol.directDeepSeek;
  }

  final targetUrl = switch (mode) {
    DevGatewayProtocol.v2Proxy =>
      isConfigured ? proxyUrl : devCreds.customGateway.trim(),
    DevGatewayProtocol.legacyMessagesProxy => devCreds.customGateway.trim(),
    DevGatewayProtocol.directDeepSeek || DevGatewayProtocol.auto =>
      devCreds.customGateway.trim().isNotEmpty
          ? devCreds.customGateway.trim()
          : 'https://api.deepseek.com/chat/completions',
  };

  final expectsOpenAi = mode == DevGatewayProtocol.directDeepSeek ||
      mode == DevGatewayProtocol.legacyMessagesProxy;
  final userContent = customUserContent ?? jsonEncode(input);
  final body = expectsOpenAi
      ? jsonEncode(<String, dynamic>{
          'model': devCreds.effectiveModel,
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

  final effectiveSecret =
      isConfigured ? appSecret : devCreds.proxyAppSecret.trim();
  final headers = mode == DevGatewayProtocol.directDeepSeek
      ? <String, String>{
          'Content-Type': 'application/json',
          'Authorization': 'Bearer ${devCreds.deepSeekApiKey.trim()}',
        }
      : <String, String>{
          'Content-Type': 'application/json',
          'X-App-Secret': effectiveSecret,
          'X-Install-Id': installId,
        };

  return BuiltAiHttpSpec(
    uri: Uri.parse(targetUrl),
    headers: headers,
    body: body,
    expectsOpenAiEnvelope: expectsOpenAi,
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
  if (decoded['choices'] is! List) {
    // Allow compatible proxy responses that already unwrapped the JSON payload.
    return decoded.containsKey('error') ? null : decoded;
  }
  final choices = decoded['choices'] as List<dynamic>;
  if (choices.isEmpty) return null;
  final first = choices.first;
  if (first is! Map<String, dynamic>) return null;
  final msg = first['message'];
  if (msg is! Map<String, dynamic>) return null;
  final content = msg['content'];
  if (content is! String || content.trim().isEmpty) return null;
  final inner = jsonDecode(content);
  return inner is Map<String, dynamic> ? inner : null;
}
