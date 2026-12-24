import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Compile-time flag: `true` only in debug builds or explicit developer test builds.
/// Standard `--release` builds evaluate this to `false` and tree-shake all dev UI/channels.
const bool kEnableDevAiChannel =
    kDebugMode || bool.fromEnvironment('LINGFER_DEV_CHANNEL');

/// Gateway wire protocol selectable in developer/internal test builds (`AI1`).
enum DevGatewayProtocol {
  auto,
  v2Proxy,
  legacyMessagesProxy,
  directDeepSeek;

  static DevGatewayProtocol fromStorage(String raw) {
    for (final p in DevGatewayProtocol.values) {
      if (p.name == raw.trim()) return p;
    }
    return DevGatewayProtocol.auto;
  }
}

/// Snapshot of developer-configured AI credentials stored in Keychain / AndroidKeyStore.
@immutable
class DevAiCredentials {
  const DevAiCredentials({
    this.deepSeekApiKey = '',
    this.customGateway = '',
    this.proxyAppSecret = '',
    this.modelName = '',
    this.protocol = DevGatewayProtocol.auto,
  });

  final String deepSeekApiKey;
  final String customGateway;
  final String proxyAppSecret;
  final String modelName;
  final DevGatewayProtocol protocol;

  String get effectiveModel =>
      modelName.trim().isNotEmpty ? modelName.trim() : 'deepseek-chat';

  bool get hasProxyOverride =>
      customGateway.trim().isNotEmpty && proxyAppSecret.trim().isNotEmpty;

  bool get hasDirectKey => deepSeekApiKey.trim().isNotEmpty;

  bool get hasAnyActiveCredential => hasProxyOverride || hasDirectKey;
}

/// Debug/developer secure credential helper (`Phase C3` & `AI1`).
/// Unified across Dart entry, settings sheet, iOS Keychain, and Android KeyStore.
/// Never active in standard production `--release` builds (`!kEnableDevAiChannel`).
class DebugAiCredentialStore {
  const DebugAiCredentialStore({MethodChannel? channel}) : _channel = channel;

  final MethodChannel? _channel;
  static final Map<String, String> _memoryCache = <String, String>{};

  MethodChannel get _devChannel =>
      _channel ?? const MethodChannel('lingfer/secure_dev_store');

  Future<String> _readKey(String storageKey) async {
    if (!kEnableDevAiChannel) return '';
    final mem = _memoryCache[storageKey];
    if (mem != null && mem.isNotEmpty) return mem;
    try {
      final res = await _devChannel.invokeMethod<String>(
        'readSecret',
        <String, dynamic>{'key': storageKey},
      );
      final trimmed = (res ?? '').trim();
      _memoryCache[storageKey] = trimmed;
      return trimmed;
    } catch (_) {
      return _memoryCache[storageKey] ?? '';
    }
  }

  Future<void> _writeKey(String storageKey, String rawValue) async {
    if (!kEnableDevAiChannel) return;
    final trimmed = rawValue.trim();
    _memoryCache[storageKey] = trimmed;
    try {
      await _devChannel.invokeMethod<void>(
        'writeSecret',
        <String, dynamic>{'key': storageKey, 'value': trimmed},
      );
    } catch (_) {
      // Fallback to in-memory session storage in headless tests.
    }
  }

  Future<String> readDeepSeekKey() => _readKey('dev_deepseek_api_key');
  Future<void> writeDeepSeekKey(String apiKey) =>
      _writeKey('dev_deepseek_api_key', apiKey);

  Future<String> readCustomGateway() => _readKey('dev_custom_gateway');
  Future<void> writeCustomGateway(String url) =>
      _writeKey('dev_custom_gateway', url);

  Future<String> readProxyAppSecret() => _readKey('dev_proxy_app_secret');
  Future<void> writeProxyAppSecret(String secret) =>
      _writeKey('dev_proxy_app_secret', secret);

  Future<String> readModelName() => _readKey('dev_deepseek_model');
  Future<void> writeModelName(String model) =>
      _writeKey('dev_deepseek_model', model);

  Future<DevGatewayProtocol> readProtocol() async =>
      DevGatewayProtocol.fromStorage(await _readKey('dev_gateway_protocol'));
  Future<void> writeProtocol(DevGatewayProtocol protocol) =>
      _writeKey('dev_gateway_protocol', protocol.name);

  Future<DevAiCredentials> readAll() async {
    if (!kEnableDevAiChannel) return const DevAiCredentials();
    return DevAiCredentials(
      deepSeekApiKey: await readDeepSeekKey(),
      customGateway: await readCustomGateway(),
      proxyAppSecret: await readProxyAppSecret(),
      modelName: await readModelName(),
      protocol: await readProtocol(),
    );
  }

  static String systemPromptForTask(String task) {
    switch (task) {
      case 'sense':
        return 'You are a concise English-to-Chinese contextual lexicographer. '
            'Given JSON {"word":"...","sentence":"..."}, return strict JSON: '
            '{"sense_zh":"<=20 Chinese chars","pos":"n./v./adj./adv.","note":"optional <=25 chars"}';
      case 'paragraph_sense':
        return 'Given JSON {"paragraph":"...","words":["w1",...]}, return strict JSON '
            'mapping each target word ONLY (do NOT include adjacent object nouns) '
            'to its exact 2-4 Chinese char meaning in this paragraph, no POS or '
            'parentheses (e.g. "address" in "address gradients" -> "解决"): {"w1":"语境义"}';
      case 'translate':
        return 'Translate JSON {"text":"..."} from its source language into natural Simplified Chinese '
            '(if the input is already Classical or dense academic Chinese, rewrite it into clear, accessible modern vernacular Chinese explanation instead of repeating verbatim). '
            'Return strict JSON: {"translation_zh":"..."}';
      case 'contextual_translate':
        return 'You are an expert multilingual-to-Chinese academic and literary translator & classical/scholarly Chinese interpreter. '
            'The user message contains <document_context> (ONLY background to resolve pronouns, coreference, acronyms, and domain terms — NEVER translate or summarize <document_context>) '
            'and <target_passage style="academic|literary" ...> (the ONLY text to translate/interpret). '
            'If <target_passage> is in any foreign language (English, Japanese, French, German, Spanish, Russian, etc.), translate it faithfully into natural Simplified Chinese; '
            'in academic style, preserve specialized original-language technical terms in parentheses on first appearance, e.g. 多头注意力 (multi-head attention). '
            'If <target_passage> is ALREADY in Chinese or Classical Chinese (lang="zh" or Chinese text), provide a clear, accessible modern plain-Chinese interpretation (白话通俗释读) rather than repeating the text verbatim. '
            'Return strict JSON only: {"translation_zh":"..."}';
      case 'passage_explain':
        return 'You are a concise, text-grounded reading comprehension guide for Chinese university students and researchers reading multilingual or Chinese works. '
            'Use <document_context> STRICTLY ONLY to resolve coreference, acronyms, captions, and structural context — NEVER summarize <document_context>. '
            'Explain ONLY <target_passage style="academic|literary" ...> in Simplified Chinese. '
            'If style="academic", role_in_context explains argumentative role and domain terms. '
            'If style="literary", role_in_context explains tone, rhetoric, and subtext, and MUST NOT contain the word "论证". '
            'Hard limits: core_meaning <= 40 Chinese chars; role_in_context <= 50 Chinese chars; '
            'key_points: 0 to 2 objects {"span":"<exact phrase copied from target_passage>","explanation":"<specific antecedent or explanation in Chinese <=55 chars>"}. '
            'If no concrete coreference or trap exists, output "key_points":[]. '
            'Return strict JSON only: {"core_meaning":"...","role_in_context":"...","key_points":[...]}';
      case 'ocr_cleanup':
      default:
        return 'Fix OCR hyphenation/typos in JSON {"text":"..."} without rewriting. Return strict JSON: {"text":"..."}';
    }
  }
}
