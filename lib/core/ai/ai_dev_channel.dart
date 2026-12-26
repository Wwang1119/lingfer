import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Both native bridges apply the same build gate. A public build has neither
/// a developer entry point nor access to the device's development store.
const bool kEnableDevAiChannel =
    kDebugMode || bool.fromEnvironment('LINGFER_DEV_CHANNEL');

enum DevGatewayProtocol {
  auto,
  v2Proxy,
  legacyMessagesProxy;

  static DevGatewayProtocol? fromStorage(String raw) {
    if (raw.isEmpty) return auto;
    return values.where((p) => p.name == raw).firstOrNull;
  }
}

enum DeveloperProxyIssue { gateway, credential, model }

/// This is a client-to-proxy credential. Model access stays on the server.
@immutable
class DevAiCredentials {
  const DevAiCredentials({
    this.customGateway = '',
    this.proxyAppSecret = '',
    this.modelName = '',
    this.protocol = DevGatewayProtocol.auto,
  });

  final String customGateway;
  final String proxyAppSecret;
  final String modelName;
  final DevGatewayProtocol protocol;

  String get effectiveModel =>
      modelName.isNotEmpty ? modelName : 'deepseek-chat';

  DevGatewayProtocol get effectiveProtocol {
    if (protocol != DevGatewayProtocol.auto) return protocol;
    final path = Uri.tryParse(customGateway)?.path ?? '';
    return path.replaceFirst(RegExp(r'/+$'), '').endsWith('/v1/ai')
        ? DevGatewayProtocol.v2Proxy
        : DevGatewayProtocol.legacyMessagesProxy;
  }

  static final _printableToken = RegExp(r'^[!-~]{1,1024}$');
  static final _nonProxy = RegExp(r'^(sk[-_]|your-)', caseSensitive: false);
  static bool acceptsProxySecret(String token) =>
      _printableToken.hasMatch(token) && !_nonProxy.hasMatch(token);

  DeveloperProxyIssue? get issue {
    final uri = Uri.tryParse(customGateway);
    if (uri == null ||
        uri.scheme != 'https' ||
        uri.host.isEmpty ||
        uri.userInfo.isNotEmpty ||
        uri.hasFragment ||
        uri.hasQuery ||
        customGateway.length > 2048 ||
        customGateway.contains(RegExp(r'[\s\\@]')) ||
        uri.host.replaceFirst(RegExp(r'\.$'), '') == 'api.deepseek.com' ||
        uri.port < 1 ||
        uri.port > 65535) {
      return DeveloperProxyIssue.gateway;
    }
    if (!acceptsProxySecret(proxyAppSecret)) {
      return DeveloperProxyIssue.credential;
    }
    if (modelName.isNotEmpty &&
        !RegExp(r'^[A-Za-z0-9._:/-]{1,128}$').hasMatch(modelName)) {
      return DeveloperProxyIssue.model;
    }
    return null;
  }

  String encode() => jsonEncode({
    'v': 1,
    'gateway': customGateway,
    'secret': proxyAppSecret,
    'model': modelName,
    'protocol': protocol.name,
  });

  static DevAiCredentials decode(String text) {
    try {
      final data = jsonDecode(text) as Map<String, dynamic>;
      if (data['v'] == 1) {
        final result = DevAiCredentials(
          customGateway: data['gateway'] as String,
          proxyAppSecret: data['secret'] as String,
          modelName: data['model'] as String,
          protocol: DevGatewayProtocol.fromStorage(data['protocol'] as String)!,
        );
        if (result.issue == null) return result;
      }
    } catch (_) {
      // Never include stored values in an exception or log.
    }
    throw const FormatException('Invalid development proxy settings');
  }
}

/// Store the endpoint, protocol and credential in one secure item. A failed
/// write never produces a usable in-memory configuration.
class DebugAiCredentialStore {
  const DebugAiCredentialStore({MethodChannel? channel}) : _channel = channel;
  final MethodChannel? _channel;
  static const snapshot = 'dev_proxy_snapshot_v2';
  MethodChannel get _devChannel =>
      _channel ?? const MethodChannel('lingfer/secure_dev_store');

  Future<String> _read(String key) async {
    final result = await _devChannel
        .invokeMethod<String>('readSecret', {'key': key})
        .timeout(const Duration(seconds: 8));
    return result?.trim() ?? '';
  }

  Future<DevAiCredentials> readAll() async {
    if (!kEnableDevAiChannel) return const DevAiCredentials();
    final saved = await _read(snapshot);
    if (saved.isNotEmpty) return DevAiCredentials.decode(saved);
    // Older development builds used separate fields. Only a complete proxy
    // can be offered for review. Never request a legacy model key.
    final gateway = await _read('dev_custom_gateway');
    if (gateway.isEmpty) return const DevAiCredentials();
    final protocol = DevGatewayProtocol.fromStorage(
      await _read('dev_gateway_protocol'),
    );
    if (protocol == null) return const DevAiCredentials();
    final legacy = DevAiCredentials(
      customGateway: gateway,
      proxyAppSecret: await _read('dev_proxy_app_secret'),
      modelName: await _read('dev_deepseek_model'),
      protocol: protocol,
    );
    return legacy.issue == null ? legacy : const DevAiCredentials();
  }

  Future<void> writeAll(DevAiCredentials credentials) async {
    if (!kEnableDevAiChannel || credentials.issue != null) {
      throw const FormatException('Invalid development proxy settings');
    }
    await _devChannel
        .invokeMethod<void>('writeSecret', {
          'key': snapshot,
          'value': credentials.encode(),
        })
        .timeout(const Duration(seconds: 8));
  }

  Future<void> clear() async {
    if (!kEnableDevAiChannel) return;
    await _devChannel
        .invokeMethod<void>('clearAll')
        .timeout(const Duration(seconds: 8));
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
