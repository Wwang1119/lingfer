import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:uuid/uuid.dart';

import '../../app/ai_status_strings.dart';
import '../../app/strings.dart';
import '../../app/theme/app_theme.dart';
import '../../features/reader/domain/book_context_envelope.dart';
import '../db/providers.dart';
import '../db/tables.dart';
import '../db/vocab_dao.dart';
import '../errors/app_error.dart';
import 'ai_dev_channel.dart';
import 'ai_models.dart';
import 'ai_sse_parser.dart';

export 'ai_models.dart' show SenseResult;
export 'ai_sse_parser.dart'
    show AiUsageMetrics, ComprehensionStreamSnapshot, PassageExplainResult, PassageKeyPoint;

const String _kInstallIdPrefKey = 'lingfer.v2.install_id';
const String _kDefaultPromptVersion = 'v1';
const String _kCompiledProxyUrl = String.fromEnvironment('DEEPSEEK_PROXY_URL');
const String _kCompiledAppSecret = String.fromEnvironment('APP_SECRET');

/// Sole AI network gateway across the entire app (`T3.2`, `Phase C`, & `AI1`).
/// Checks SQLite `ai_cache` first, attaches `X-Install-Id`, classifies errors,
/// and never caches incomplete or interrupted streams.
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
  final String _proxyUrl, _appSecret;
  final String? _fixedInstallId;
  final DebugAiCredentialStore _devStore;
  final Duration _timeout;

  static const Uuid _uuid = Uuid();
  String? _cachedInstallId;
  bool _allowedForSession = false;
  final ValueNotifier<int> consentRevision = ValueNotifier<int>(0);

  bool get _usesAliyun => Uri.tryParse(_proxyUrl)?.host == 'api.lingfer.cn';
  bool get canEnableAliyun =>
      _proxyUrl == 'https://api.lingfer.cn/v1/ai' && _appSecret.isNotEmpty;
  bool get aliyunAllowed => canEnableAliyun && _allowedForSession;

  void allowAliyunForSession(bool value) {
    final next = canEnableAliyun && value;
    if (_allowedForSession != next) {
      _allowedForSession = next;
      consentRevision.value += 1;
    }
  }

  bool get isConfigured =>
      _usesAliyun ? aliyunAllowed : _proxyUrl.isNotEmpty && _appSecret.isNotEmpty;

  void _checkAliyunConsent() {
    if (_usesAliyun && !aliyunAllowed) {
      throw const LingferError(
        kind: LingferErrorKind.unconfiguredAi,
        userMessage: LingferAiStatusStrings.aliyunConsentOff,
      );
    }
  }

  Future<bool> hasActiveEndpoint() async {
    if (isConfigured) return true;
    return kEnableDevAiChannel &&
        (await _devStore.readAll()).hasAnyActiveCredential;
  }

  Future<LingferError?> diagnoseLookupAvailability({required String sentence}) async =>
      buildLookupAvailabilityError(
        sentence: sentence,
        hasEndpoint: await hasActiveEndpoint(),
        canEnableAliyun: canEnableAliyun,
        aliyunAllowed: aliyunAllowed,
      );

  Future<String> getOrCreateInstallId() async {
    if (_fixedInstallId != null && _fixedInstallId.isNotEmpty) return _fixedInstallId;
    if (_cachedInstallId != null) return _cachedInstallId!;
    final existing = _prefs?.getString(_kInstallIdPrefKey);
    if (existing != null && existing.isNotEmpty) return _cachedInstallId = existing;
    final generated = _uuid.v4();
    await _prefs?.setString(_kInstallIdPrefKey, generated);
    return _cachedInstallId = generated;
  }

  Future<SenseResult> sense({
    required String word,
    required String sentence,
    String promptVersion = _kDefaultPromptVersion,
  }) async {
    if (sentence.trim().isEmpty) {
      throw const LingferError(
        kind: LingferErrorKind.missingContextSentence,
        userMessage: LingferAiStatusStrings.missingSentence,
      );
    }
    final jsonMap = await _executeTask(
      task: 'sense', promptVersion: promptVersion,
      input: <String, dynamic>{'word': word.trim(), 'sentence': sentence.trim()},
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

  Future<Map<String, String>> paragraphSense({
    required String paragraph,
    required List<String> words,
    String promptVersion = _kDefaultPromptVersion,
  }) async {
    final p = paragraph.trim();
    final w = words.map((s) => s.toLowerCase().trim()).where((s) => s.isNotEmpty).toSet().toList()..sort();
    if (p.isEmpty || w.isEmpty) return const <String, String>{};
    final jsonMap = await _executeTask(
      task: 'paragraph_sense', promptVersion: promptVersion,
      input: <String, dynamic>{
        'paragraph': p.length > 2200 ? p.substring(0, 2200) : p,
        'words': w.take(6).toList(growable: false),
      },
    );
    return normalizeParagraphSenseResponse(jsonMap);
  }

  Future<String> translate({
    required String text,
    String promptVersion = _kDefaultPromptVersion,
  }) async {
    final t = text.trim();
    final jsonMap = await _executeTask(
      task: 'translate', promptVersion: promptVersion,
      input: <String, dynamic>{'text': t.length > 2000 ? t.substring(0, 2000) : t},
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
      task: 'ocr_cleanup', promptVersion: promptVersion,
      input: <String, dynamic>{'text': trimmed},
    );
    final cleaned = (jsonMap['text'] as String? ?? '').trim();
    return cleaned.isNotEmpty ? cleaned : trimmed;
  }

  Stream<ComprehensionStreamSnapshot<String>> streamContextualTranslate({
    required BookContextEnvelope envelope,
    String promptVersion = _kDefaultPromptVersion,
  }) =>
      AiSseJsonExtractor.mapTranslationSnapshots(
        _streamEnvelopeJson(
          task: 'contextual_translate', promptVersion: promptVersion,
          envelope: envelope, fallbackErrorMsg: LingferStrings.paragraphTranslationFailed,
        ),
      );

  Stream<ComprehensionStreamSnapshot<PassageExplainResult>> streamPassageExplain({
    required BookContextEnvelope envelope,
    String promptVersion = _kDefaultPromptVersion,
  }) =>
      AiSseJsonExtractor.mapExplainSnapshots(
        _streamEnvelopeJson(
          task: 'passage_explain', promptVersion: promptVersion,
          envelope: envelope, fallbackErrorMsg: LingferStrings.passageGuideFailed,
        ),
      );

  Stream<ComprehensionStreamSnapshot<String>> _streamEnvelopeJson({
    required String task,
    required String promptVersion,
    required BookContextEnvelope envelope,
    required String fallbackErrorMsg,
  }) async* {
    final cacheKey = AiCacheKeyGenerator.forComprehension(
      task: task, promptVersion: promptVersion, bookId: envelope.bookId,
      paragraphHash: envelope.paragraphHash, contextHash: envelope.contextHash,
    );
    final cachedMap = tryDecodeCompleteCachedPayload(
      await _vocabDao.getCachedAiResponse(cacheKey), task: task,
    );
    if (cachedMap != null) {
      yield ComprehensionStreamSnapshot<String>(
        value: jsonEncode(cachedMap), isDone: true, fromCache: true,
      );
      return;
    }

    final spec = await _prepareSpec(
      task: task, promptVersion: promptVersion,
      input: envelope.toTaskInputMap(),
      customUserContent: envelope.toXmlUserMessage(),
      stream: true,
    );

    try {
      final req = http.Request('POST', spec.uri)
        ..headers.addAll(spec.headers)
        ..body = spec.body;
      final streamed =
          await _httpClient.send(req).timeout(const Duration(seconds: 28));
      if (streamed.statusCode != 200) {
        final errBody = await streamed.stream.bytesToString().catchError((_) => '');
        throw mapAiHttpStatusError(streamed.statusCode, responseBody: errBody);
      }
      final buf = StringBuffer();
      AiUsageMetrics? usage;
      var sawDone = false;
      await for (final line in streamed.stream
          .timeout(const Duration(seconds: 25))
          .transform(utf8.decoder)
          .transform(const LineSplitter())) {
        final frame = AiSseJsonExtractor.parseSseLine(line);
        if (frame == null) continue;
        if (frame.usage != null) usage = frame.usage;
        if (frame.delta != null && frame.delta!.isNotEmpty) {
          buf.write(frame.delta!);
          yield ComprehensionStreamSnapshot<String>(
            value: buf.toString(), isDone: false, usage: usage,
          );
        }
        if (frame.isDone) {
          sawDone = true;
          break;
        }
      }
      if (!sawDone) {
        throw const LingferError(
          kind: LingferErrorKind.upstreamFailure,
          userMessage: LingferAiStatusStrings.streamInterrupted,
        );
      }
      final decoded = jsonDecode(buf.toString().trim());
      if (decoded is! Map<String, dynamic> || !isCompleteAiTaskPayload(task, decoded)) {
        throw LingferError(
          kind: LingferErrorKind.upstreamFailure, userMessage: fallbackErrorMsg,
        );
      }
      final canonical = jsonEncode(decoded);
      await _vocabDao.putCachedAiResponse(
        key: cacheKey, jsonValue: canonical, createdAt: DateTime.now(),
      );
      yield ComprehensionStreamSnapshot<String>(
        value: canonical, isDone: true, usage: usage,
      );
    } catch (err) {
      throw mapAiTransportException(err, fallbackErrorMsg);
    }
  }

  Future<BuiltAiHttpSpec> _prepareSpec({
    required String task,
    required String promptVersion,
    required Map<String, dynamic> input,
    String? customUserContent,
    bool stream = false,
  }) async {
    var devCreds = const DevAiCredentials();
    if (!isConfigured && kEnableDevAiChannel) devCreds = await _devStore.readAll();
    if (!isConfigured && !devCreds.hasAnyActiveCredential) {
      _checkAliyunConsent();
      throw const LingferError(
        kind: LingferErrorKind.unconfiguredAi,
        userMessage: LingferAiStatusStrings.unconfigured,
      );
    }
    final installId = await getOrCreateInstallId();
    if (!devCreds.hasAnyActiveCredential) _checkAliyunConsent();
    return buildAiHttpSpec(
      isConfigured: isConfigured, proxyUrl: _proxyUrl, appSecret: _appSecret,
      installId: installId, devCreds: devCreds, task: task,
      promptVersion: promptVersion, input: input,
      customUserContent: customUserContent, stream: stream,
    );
  }

  Future<Map<String, dynamic>> _executeTask({
    required String task,
    required String promptVersion,
    required Map<String, dynamic> input,
  }) async {
    final cacheKey = AiCacheKeyGenerator.generate(
      task: task, promptVersion: promptVersion, input: jsonEncode(input),
    );
    final cachedMap = tryDecodeCompleteCachedPayload(
      await _vocabDao.getCachedAiResponse(cacheKey), task: task,
    );
    if (cachedMap != null) return cachedMap;

    final spec = await _prepareSpec(
      task: task, promptVersion: promptVersion, input: input,
    );
    LingferError? lastError;
    for (var attempt = 0; attempt < 2; attempt++) {
      if (!spec.expectsOpenAiEnvelope && _usesAliyun) _checkAliyunConsent();
      try {
        final response = await _httpClient
            .post(spec.uri, headers: spec.headers, body: spec.body)
            .timeout(_timeout);
        final bodyStr = utf8.decode(response.bodyBytes, allowMalformed: true);
        if (response.statusCode == 200) {
          final rawJson = jsonDecode(bodyStr);
          final parsed = spec.expectsOpenAiEnvelope
              ? extractOpenAiChoiceJson(rawJson)
              : (rawJson is Map<String, dynamic> ? rawJson : null);
          if (parsed != null && isCompleteAiTaskPayload(task, parsed)) {
            await _vocabDao.putCachedAiResponse(
              key: cacheKey, jsonValue: jsonEncode(parsed), createdAt: DateTime.now(),
            );
            return parsed;
          }
          throw const LingferError(
            kind: LingferErrorKind.upstreamFailure,
            userMessage: LingferStrings.contextSenseUnavailable,
          );
        }
        final mapped = mapAiHttpStatusError(response.statusCode, responseBody: bodyStr);
        if (isNonRetryableAiHttpStatus(response.statusCode)) throw mapped;
        lastError = mapped;
      } catch (err) {
        final mapped = mapAiTransportException(err, LingferStrings.contextSenseUnavailable);
        if (!mapped.kind.isRecoverableAiError ||
            mapped.kind == LingferErrorKind.rateLimited ||
            mapped.kind == LingferErrorKind.budgetExceeded ||
            mapped.kind == LingferErrorKind.timeout) {
          throw mapped;
        }
        lastError = mapped;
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
