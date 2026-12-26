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
import 'ai_text.dart';

export 'ai_models.dart' show SenseResult;
export 'ai_sse_parser.dart'
    show
        AiUsageMetrics,
        ComprehensionStreamSnapshot,
        PassageExplainResult,
        PassageKeyPoint;

part 'ai_transport.dart';
part 'developer_proxy.dart';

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
  }) : _vocabDao = vocabDao,
       _httpClient = httpClient ?? http.Client(),
       _ownsClient = httpClient == null,
       _prefs = prefs,
       _proxyUrl = (proxyUrl ?? _kCompiledProxyUrl).trim(),
       _testEndpoint = kDebugMode && proxyUrl != null && appSecret != null,
       _appSecret = (appSecret ?? _kCompiledAppSecret).trim(),
       _fixedInstallId = fixedInstallId,
       _devStore = devStore ?? const DebugAiCredentialStore(),
       _timeout = timeout;

  final VocabDao _vocabDao;
  final http.Client _httpClient;
  final bool _ownsClient;
  bool _closed = false;
  final SharedPreferences? _prefs;
  final String _proxyUrl, _appSecret;

  // Only tests inject both arguments. A build-time URL must always go
  // through the production opt-in, even when building without our script.
  final bool _testEndpoint;
  final String? _fixedInstallId;
  final DebugAiCredentialStore _devStore;
  final Duration _timeout;

  static const Uuid _uuid = Uuid();
  String? _cachedInstallId;
  bool _allowedForSession = false;
  DevAiCredentials? _development;
  bool _changingDevelopment = false;
  final ValueNotifier<int> consentRevision = ValueNotifier<int>(0);

  void dispose() {
    if (_closed) return;
    _closed = true;
    _allowedForSession = false;
    _development = null;
    consentRevision.value++;
    consentRevision.dispose();
    if (_ownsClient) _httpClient.close();
  }

  bool get _usesAliyun => Uri.tryParse(_proxyUrl)?.host == 'api.lingfer.cn';
  bool get canEnableAliyun =>
      _proxyUrl == 'https://api.lingfer.cn/v1/ai' &&
      DevAiCredentials.acceptsProxySecret(_appSecret);
  bool get aliyunAllowed => canEnableAliyun && _allowedForSession;

  void allowAliyunForSession(bool value) {
    if (_closed) return;
    final next = canEnableAliyun && value;
    if (_allowedForSession != next) {
      _allowedForSession = next;
      consentRevision.value += 1;
    }
  }

  Stream<int> watchCacheCount() => _vocabDao.watchAiCacheCount();

  /// Revoke the production session and cancel queued/inflight jobs *before*
  /// clearing just this profile's SQLite responses. Reopening is opt-in.
  Future<int> clearLocalCache() {
    if (_closed) throw StateError('AI session closed');
    _allowedForSession = false;
    _development = null;
    consentRevision.value++;
    return _vocabDao.clearAiCache();
  }

  bool get isConfigured =>
      !_closed &&
      (_usesAliyun
          ? aliyunAllowed
          : (_testEndpoint &&
                    _proxyUrl.isNotEmpty &&
                    DevAiCredentials.acceptsProxySecret(_appSecret)) ||
                developerProxyActive);

  void _checkAliyunConsent() {
    if (_usesAliyun && !aliyunAllowed) {
      throw const LingferError(
        kind: LingferErrorKind.unconfiguredAi,
        userMessage: LingferAiStatusStrings.aliyunConsentOff,
      );
    }
  }

  Future<bool> hasActiveEndpoint() async => isConfigured;

  Future<LingferError?> diagnoseLookupAvailability({
    required String sentence,
  }) async => buildLookupAvailabilityError(
    sentence: sentence,
    hasEndpoint: await hasActiveEndpoint(),
    canEnableAliyun: canEnableAliyun,
    aliyunAllowed: aliyunAllowed,
  );

  Future<String> getOrCreateInstallId() async {
    if (_fixedInstallId != null && _fixedInstallId.isNotEmpty) {
      return _fixedInstallId;
    }
    if (_cachedInstallId != null) return _cachedInstallId!;
    final existing = _prefs?.getString(_kInstallIdPrefKey);
    if (existing != null && existing.isNotEmpty) {
      return _cachedInstallId = existing;
    }
    final generated = _uuid.v4();
    _cachedInstallId = generated;
    await _prefs?.setString(_kInstallIdPrefKey, generated);
    return generated;
  }

  Future<SenseResult> sense({
    required String word,
    required String sentence,
    AiCancellation? cancellation,
    String promptVersion = _kDefaultPromptVersion,
  }) async {
    if (sentence.trim().isEmpty) {
      throw const LingferError(
        kind: LingferErrorKind.missingContextSentence,
        userMessage: LingferAiStatusStrings.missingSentence,
      );
    }
    if (word.trim().isEmpty || word.trim().length > 80) {
      throw const LingferError(
        kind: LingferErrorKind.inputTooLong,
        userMessage: '请点选一个单词，长句可用选段翻译。',
      );
    }
    final jsonMap = await _executeTask(
      task: 'sense',
      promptVersion: promptVersion,
      operation: _AiOperation(this, cancellation),
      input: <String, dynamic>{
        'word': word.trim(),
        'sentence': AiText.focus(sentence.trim(), word.trim(), AiText.sentence),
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

  Future<Map<String, String>> paragraphSense({
    required String paragraph,
    required List<String> words,
    AiCancellation? cancellation,
    String promptVersion = _kDefaultPromptVersion,
  }) async {
    final p = paragraph.trim();
    final targets =
        words
            .map((s) => s.toLowerCase().trim())
            .where((s) => s.isNotEmpty && s.length <= 64)
            .toSet()
            .toList()
          ..sort();
    if (p.isEmpty || targets.isEmpty) return const {};
    // Keep automatic gloss prefetch at one request per paragraph. Never
    // request senses for words excluded by the selected context window.
    final segment = AiText.focus(p, targets.first, AiText.paragraph);
    final lower = segment.toLowerCase();
    final selected = targets
        .where((w) => p.length <= AiText.paragraph || lower.contains(w))
        .take(8)
        .toList();
    if (selected.isEmpty) return const {};
    final jsonMap = await _executeTask(
      task: 'paragraph_sense',
      promptVersion: promptVersion,
      operation: _AiOperation(this, cancellation),
      input: {'paragraph': segment, 'words': selected},
    );
    return normalizeParagraphSenseResponse(jsonMap)
      ..removeWhere((word, _) => !selected.contains(word));
  }

  Future<String> translate({
    required String text,
    String promptVersion = _kDefaultPromptVersion,
    AiCancellation? cancellation,
  }) => _translateParts(text, promptVersion, cancellation, ocr: false);

  Future<String> cleanupOcr({
    required String text,
    String promptVersion = _kDefaultPromptVersion,
    AiCancellation? cancellation,
  }) => _translateParts(text, promptVersion, cancellation, ocr: true);

  Future<String> _translateParts(
    String text,
    String promptVersion,
    AiCancellation? cancellation, {
    required bool ocr,
  }) async {
    final operation = _AiOperation(this, cancellation);
    final parts = AiText.split(
      text.trim(),
      ocr ? AiText.ocr : AiText.translation,
    );
    final result = <String>[];
    for (final part in parts) {
      final raw = part.trim();
      if (raw.isEmpty) continue;
      final payload = await _executeTask(
        task: ocr ? 'ocr_cleanup' : 'translate',
        promptVersion: promptVersion,
        operation: operation,
        input: {'text': raw},
      );
      operation.check();
      final value = payload[ocr ? 'text' : 'translation_zh'] as String;
      result.add(value.trim());
    }
    return result.join('\n');
  }

  Stream<ComprehensionStreamSnapshot<String>> streamContextualTranslate({
    required BookContextEnvelope envelope,
    String promptVersion = _kDefaultPromptVersion,
    AiCancellation? cancellation,
  }) async* {
    final operation = _AiOperation(this, cancellation);
    final parts = AiText.split(
      envelope.targetPassage.trim(),
      AiText.passage,
    ).map((part) => part.trim()).where((part) => part.isNotEmpty).toList();
    if (parts.isEmpty) {
      throw const LingferError(
        kind: LingferErrorKind.missingContextSentence,
        userMessage: '请先选中需要翻译的原文。',
      );
    }
    final completed = <String>[];
    var allCached = true;
    AiUsageMetrics? total;
    for (var i = 0; i < parts.length; i++) {
      operation.check();
      final source = _streamEnvelopeJson(
        task: 'contextual_translate',
        promptVersion: promptVersion,
        envelope: envelope.withTarget(parts[i]),
        operation: operation,
        fallbackErrorMsg: LingferStrings.paragraphTranslationFailed,
      );
      await for (final snap in AiSseJsonExtractor.mapTranslationSnapshots(
        source,
      )) {
        operation.check();
        if (snap.isDone && snap.usage != null) {
          total = _sumUsage(total, snap.usage!);
        }
        allCached = allCached && snap.fromCache;
        final combined = [...completed, snap.value].join('\n');
        yield ComprehensionStreamSnapshot<String>(
          value: combined,
          isDone: snap.isDone && i == parts.length - 1,
          fromCache: allCached,
          usage: snap.isDone ? total : snap.usage,
        );
        if (snap.isDone) completed.add(snap.value);
      }
    }
  }

  AiUsageMetrics _sumUsage(AiUsageMetrics? earlier, AiUsageMetrics current) =>
      AiUsageMetrics(
        promptTokens: (earlier?.promptTokens ?? 0) + current.promptTokens,
        completionTokens:
            (earlier?.completionTokens ?? 0) + current.completionTokens,
        promptCacheHitTokens:
            (earlier?.promptCacheHitTokens ?? 0) + current.promptCacheHitTokens,
      );

  Stream<ComprehensionStreamSnapshot<PassageExplainResult>>
  streamPassageExplain({
    required BookContextEnvelope envelope,
    String promptVersion = _kDefaultPromptVersion,
    AiCancellation? cancellation,
  }) async* {
    if (envelope.targetPassage.trim().length > AiText.passage) {
      throw const LingferError(
        kind: LingferErrorKind.inputTooLong,
        userMessage: '这段原文较长。导读每次可解读最多 3,600 个字符，请缩小选段，或切到译文查看完整翻译。',
      );
    }
    yield* AiSseJsonExtractor.mapExplainSnapshots(
      _streamEnvelopeJson(
        task: 'passage_explain',
        promptVersion: promptVersion,
        operation: _AiOperation(this, cancellation),
        envelope: envelope.withTarget(envelope.targetPassage.trim()),
        fallbackErrorMsg: LingferStrings.passageGuideFailed,
      ),
    );
  }
}

final aiClientProvider = Provider<AiClient>((ref) {
  final client = AiClient(
    vocabDao: ref.watch(vocabDaoProvider),
    prefs: ref.watch(sharedPreferencesProvider),
  );
  ref.onDispose(client.dispose);
  return client;
});
