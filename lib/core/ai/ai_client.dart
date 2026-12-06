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
import 'ai_dev_channel.dart';
import 'ai_models.dart';

export 'ai_models.dart' show SenseResult;

const String _kInstallIdPrefKey = 'lingfer.v2.install_id';
const String _kDefaultPromptVersion = 'v1';

const String _kCompiledProxyUrl = String.fromEnvironment('DEEPSEEK_PROXY_URL');
const String _kCompiledAppSecret = String.fromEnvironment('APP_SECRET');

/// Sole AI network gateway across the entire app (`T3.2` & `Phase C`).
/// Checks SQLite `ai_cache` first, attaches `X-Install-Id`, and retries once.
class AiClient {
  AiClient({
    required VocabDao vocabDao,
    http.Client? httpClient,
    SharedPreferences? prefs,
    String? proxyUrl,
    String? appSecret,
    String? fixedInstallId,
    DebugAiCredentialStore? devStore,
    Duration timeout = const Duration(seconds: 15),
  })  : _vocabDao = vocabDao,
        _httpClient = httpClient ?? http.Client(),
        _prefs = prefs,
        _proxyUrl = (proxyUrl ?? _kCompiledProxyUrl).trim(),
        _appSecret = (appSecret ?? _kCompiledAppSecret).trim(),
        _fixedInstallId = fixedInstallId,
        _devStore = devStore ?? const DebugAiCredentialStore(),
        _timeout = timeout;

  final VocabDao _vocabDao;
  final http.Client _httpClient;
  final SharedPreferences? _prefs;
  final String _proxyUrl;
  final String _appSecret;
  final String? _fixedInstallId;
  final DebugAiCredentialStore _devStore;
  final Duration _timeout;

  static const Uuid _uuid = Uuid();
  String? _cachedInstallId;

  bool get isConfigured => _proxyUrl.isNotEmpty && _appSecret.isNotEmpty;

  Future<bool> hasActiveEndpoint() async {
    if (isConfigured) return true;
    if (kDebugMode) {
      final devKey = await _devStore.readDeepSeekKey();
      return devKey.isNotEmpty;
    }
    return false;
  }

  Future<String> getOrCreateInstallId() async {
    final fixed = _fixedInstallId;
    if (fixed != null && fixed.isNotEmpty) return fixed;
    if (_cachedInstallId != null) return _cachedInstallId!;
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
    final jsonMap = await _executeTask(
      task: 'sense',
      promptVersion: promptVersion,
      input: <String, dynamic>{
        'word': word.trim(),
        'sentence': sentence.trim(),
      },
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

  /// Batch paragraph contextual glossing (`Phase C1`: `paragraph_sense`).
  Future<Map<String, String>> paragraphSense({
    required String paragraph,
    required List<String> words,
    String promptVersion = _kDefaultPromptVersion,
  }) async {
    final trimmedPara = paragraph.trim();
    final normalizedWords = words
        .map((w) => w.toLowerCase().trim())
        .where((w) => w.isNotEmpty)
        .toSet()
        .toList()
      ..sort();
    if (trimmedPara.isEmpty || normalizedWords.isEmpty) {
      return const <String, String>{};
    }
    final cappedWords = normalizedWords.take(6).toList(growable: false);
    final jsonMap = await _executeTask(
      task: 'paragraph_sense',
      promptVersion: promptVersion,
      input: <String, dynamic>{
        'paragraph': trimmedPara.length > 2200
            ? trimmedPara.substring(0, 2200)
            : trimmedPara,
        'words': cappedWords,
      },
    );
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
    if (trimmed.isEmpty) return '';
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
        if (decoded is Map<String, dynamic>) return decoded;
      } catch (_) {
        // Re-fetch on corrupted cache entry.
      }
    }

    var devApiKey = '';
    var devGateway = '';
    if (!isConfigured && kDebugMode) {
      devApiKey = await _devStore.readDeepSeekKey();
      devGateway = await _devStore.readCustomGateway();
    }

    if (!isConfigured && devApiKey.isEmpty) {
      throw const LingferError(
        kind: LingferErrorKind.unconfiguredAi,
        userMessage: LingferStrings.contextSenseUnavailable,
      );
    }

    final useDirectDev = !isConfigured && kDebugMode && devApiKey.isNotEmpty;
    final installId = await getOrCreateInstallId();
    final uri = Uri.parse(
      useDirectDev
          ? (devGateway.isNotEmpty
              ? devGateway
              : 'https://api.deepseek.com/chat/completions')
          : _proxyUrl,
    );
    final body = useDirectDev
        ? jsonEncode(<String, dynamic>{
            'model': 'deepseek-chat',
            'temperature': 0.2,
            'response_format': const <String, String>{'type': 'json_object'},
            'messages': <Map<String, String>>[
              <String, String>{
                'role': 'system',
                'content': DebugAiCredentialStore.systemPromptForTask(task),
              },
              <String, String>{'role': 'user', 'content': canonicalInput},
            ],
          })
        : jsonEncode(<String, dynamic>{
            'task': task,
            'promptVersion': promptVersion,
            'input': input,
          });
    final headers = useDirectDev
        ? <String, String>{
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $devApiKey',
          }
        : <String, String>{
            'Content-Type': 'application/json',
            'X-App-Secret': _appSecret,
            'X-Install-Id': installId,
          };

    LingferError? lastError;
    for (var attempt = 0; attempt < 2; attempt++) {
      try {
        final response = await _httpClient
            .post(uri, headers: headers, body: body)
            .timeout(_timeout);

        if (response.statusCode == 200) {
          final rawJson = jsonDecode(utf8.decode(response.bodyBytes));
          final Map<String, dynamic>? parsed = useDirectDev
              ? extractOpenAiChoiceJson(rawJson)
              : (rawJson is Map<String, dynamic> ? rawJson : null);
          if (parsed != null) {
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

        final mapped = mapAiHttpStatusError(response.statusCode);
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
}

final aiClientProvider = Provider<AiClient>((ref) {
  return AiClient(
    vocabDao: ref.watch(vocabDaoProvider),
    prefs: ref.watch(sharedPreferencesProvider),
  );
});
