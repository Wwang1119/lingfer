import 'dart:async';
import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../app/strings.dart';
import '../../app/theme/app_theme.dart';
import '../db/providers.dart';
import '../db/tables.dart';
import '../db/vocab_dao.dart';
import '../errors/app_error.dart';

const String _kInstallIdPrefKey = 'lingfer.v2.install_id';
const String _kDefaultPromptVersion = 'v1';

const String _kCompiledProxyUrl = String.fromEnvironment('DEEPSEEK_PROXY_URL');
const String _kCompiledAppSecret = String.fromEnvironment('APP_SECRET');

@immutable
class SenseResult {
  const SenseResult({
    required this.senseZh,
    required this.pos,
    this.note,
  });

  factory SenseResult.fromJson(Map<String, dynamic> json) {
    return SenseResult(
      senseZh: (json['sense_zh'] as String? ?? '').trim(),
      pos: (json['pos'] as String? ?? '').trim(),
      note: (json['note'] as String?)?.trim(),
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

/// Sole AI network gateway across the entire app (`T3.2`).
/// Checks SQLite `ai_cache` first, attaches `X-Install-Id`, and retries once.
class AiClient {
  AiClient({
    required VocabDao vocabDao,
    http.Client? httpClient,
    SharedPreferences? prefs,
    String? proxyUrl,
    String? appSecret,
    String? fixedInstallId,
    Duration timeout = const Duration(seconds: 15),
  })  : _vocabDao = vocabDao,
        _httpClient = httpClient ?? http.Client(),
        _prefs = prefs,
        _proxyUrl = (proxyUrl ?? _kCompiledProxyUrl).trim(),
        _appSecret = (appSecret ?? _kCompiledAppSecret).trim(),
        _fixedInstallId = fixedInstallId,
        _timeout = timeout;

  final VocabDao _vocabDao;
  final http.Client _httpClient;
  final SharedPreferences? _prefs;
  final String _proxyUrl;
  final String _appSecret;
  final String? _fixedInstallId;
  final Duration _timeout;

  static const Uuid _uuid = Uuid();
  String? _cachedInstallId;

  bool get isConfigured => _proxyUrl.isNotEmpty && _appSecret.isNotEmpty;

  Future<String> getOrCreateInstallId() async {
    final fixed = _fixedInstallId;
    if (fixed != null && fixed.isNotEmpty) {
      return fixed;
    }
    if (_cachedInstallId != null) {
      return _cachedInstallId!;
    }
    final existing = _prefs?.getString(_kInstallIdPrefKey);
    if (existing != null && existing.isNotEmpty) {
      _cachedInstallId = existing;
      return existing;
    }
    final generated = _uuid.v4();
    _cachedInstallId = generated;
    await _prefs?.setString(_kInstallIdPrefKey, generated);
    return generated;
  }

  Future<SenseResult> sense({
    required String word,
    required String sentence,
    String promptVersion = _kDefaultPromptVersion,
  }) async {
    final input = <String, dynamic>{
      'word': word.trim(),
      'sentence': sentence.trim(),
    };
    final jsonMap = await _executeTask(
      task: 'sense',
      promptVersion: promptVersion,
      input: input,
    );
    final res = SenseResult.fromJson(jsonMap);
    if (res.senseZh.isEmpty) {
      throw const LingferError(
        kind: LingferErrorKind.upstreamFailure,
        userMessage: LingferStrings.contextSenseUnavailable,
      );
    }
    return res;
  }

  Future<String> translate({
    required String text,
    String promptVersion = _kDefaultPromptVersion,
  }) async {
    final trimmed = text.trim();
    final clipped =
        trimmed.length > 2000 ? trimmed.substring(0, 2000) : trimmed;
    final jsonMap = await _executeTask(
      task: 'translate',
      promptVersion: promptVersion,
      input: <String, dynamic>{'text': clipped},
    );
    final zh = (jsonMap['translation_zh'] as String? ?? '').trim();
    if (zh.isEmpty) {
      throw const LingferError(
        kind: LingferErrorKind.upstreamFailure,
        userMessage: LingferStrings.paragraphTranslationFailed,
      );
    }
    return zh;
  }

  Future<String> cleanupOcr({
    required String text,
    String promptVersion = _kDefaultPromptVersion,
  }) async {
    final trimmed = text.trim();
    if (trimmed.isEmpty) {
      return '';
    }
    final jsonMap = await _executeTask(
      task: 'ocr_cleanup',
      promptVersion: promptVersion,
      input: <String, dynamic>{'text': trimmed},
    );
    final cleaned = (jsonMap['text'] as String? ?? '').trim();
    return cleaned.isNotEmpty ? cleaned : trimmed;
  }

  Future<Map<String, dynamic>> _executeTask({
    required String task,
    required String promptVersion,
    required Map<String, dynamic> input,
  }) async {
    final canonicalInput = jsonEncode(input);
    final cacheKey = AiCacheKeyGenerator.generate(
      task: task,
      promptVersion: promptVersion,
      input: canonicalInput,
    );

    final cachedRaw = await _vocabDao.getCachedAiResponse(cacheKey);
    if (cachedRaw != null) {
      try {
        final decoded = jsonDecode(cachedRaw);
        if (decoded is Map<String, dynamic>) {
          return decoded;
        }
      } catch (_) {
        // Ignore corrupted cache entry and re-fetch.
      }
    }

    if (!isConfigured) {
      throw const LingferError(
        kind: LingferErrorKind.unconfiguredAi,
        userMessage: LingferStrings.contextSenseUnavailable,
      );
    }

    final installId = await getOrCreateInstallId();
    final uri = Uri.parse(_proxyUrl);
    final body = jsonEncode(<String, dynamic>{
      'task': task,
      'promptVersion': promptVersion,
      'input': input,
    });

    LingferError? lastError;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final response = await _httpClient
            .post(
              uri,
              headers: <String, String>{
                'Content-Type': 'application/json',
                'X-App-Secret': _appSecret,
                'X-Install-Id': installId,
              },
              body: body,
            )
            .timeout(_timeout);

        if (response.statusCode == 200) {
          final parsed = jsonDecode(utf8.decode(response.bodyBytes));
          if (parsed is Map<String, dynamic>) {
            await _vocabDao.putCachedAiResponse(
              key: cacheKey,
              jsonValue: jsonEncode(parsed),
              createdAt: DateTime.now(),
            );
            return parsed;
          }
          throw const LingferError(
            kind: LingferErrorKind.upstreamFailure,
            userMessage: LingferStrings.contextSenseUnavailable,
          );
        }

        final mapped = _mapStatusError(response.statusCode);
        // Do not retry deterministic auth / quota errors
        if (response.statusCode == 400 ||
            response.statusCode == 401 ||
            response.statusCode == 429 ||
            response.statusCode == 503) {
          throw mapped;
        }
        lastError = mapped;
      } on LingferError catch (err) {
        if (err.kind == LingferErrorKind.unauthorized ||
            err.kind == LingferErrorKind.rateLimited ||
            err.kind == LingferErrorKind.budgetExceeded) {
          rethrow;
        }
        lastError = err;
      } on SocketException catch (err) {
        lastError = LingferError(
          kind: LingferErrorKind.offline,
          userMessage: '当前处于离线状态，暂时无法连接 AI 服务。',
          cause: err,
        );
      } on TimeoutException catch (err) {
        lastError = LingferError(
          kind: LingferErrorKind.offline,
          userMessage: 'AI 服务响应超时，请稍后重试。',
          cause: err,
        );
      } catch (err) {
        lastError = LingferError(
          kind: LingferErrorKind.upstreamFailure,
          userMessage: LingferStrings.contextSenseUnavailable,
          cause: err,
        );
      }
    }

    throw lastError ??
        const LingferError(
          kind: LingferErrorKind.upstreamFailure,
          userMessage: LingferStrings.contextSenseUnavailable,
        );
  }

  LingferError _mapStatusError(int statusCode) {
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
}

final aiClientProvider = Provider<AiClient>((ref) {
  return AiClient(
    vocabDao: ref.watch(vocabDaoProvider),
    prefs: ref.watch(sharedPreferencesProvider),
  );
});
