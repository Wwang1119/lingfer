import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

/// Compile-time flag: `true` only in debug builds or explicit developer test builds.
/// Standard `--release` builds evaluate this to `false` and tree-shake all dev UI/channels.
const bool kEnableDevAiChannel =
    kDebugMode || bool.fromEnvironment('LINGFER_DEV_CHANNEL');

/// Debug/developer secure credential helper (`Phase C3`).
/// Never invoked or compiled into standard `--release` builds.
class DebugAiCredentialStore {
  const DebugAiCredentialStore({MethodChannel? channel}) : _channel = channel;

  final MethodChannel? _channel;
  static String _memoryKey = '';
  static String _memoryGateway = '';

  MethodChannel get _devChannel =>
      _channel ?? const MethodChannel('lingfer/secure_dev_store');

  Future<String> readDeepSeekKey() async {
    if (!kEnableDevAiChannel) return '';
    if (_memoryKey.isNotEmpty) return _memoryKey;
    try {
      final res =
          await _devChannel.invokeMethod<String>('readSecret', <String, dynamic>{
        'key': 'dev_deepseek_api_key',
      });
      _memoryKey = (res ?? '').trim();
      return _memoryKey;
    } catch (_) {
      return _memoryKey;
    }
  }

  Future<void> writeDeepSeekKey(String apiKey) async {
    if (!kEnableDevAiChannel) return;
    _memoryKey = apiKey.trim();
    try {
      await _devChannel.invokeMethod<void>('writeSecret', <String, dynamic>{
        'key': 'dev_deepseek_api_key',
        'value': _memoryKey,
      });
    } catch (_) {
      // Fallback to in-memory session key when running headless tests.
    }
  }

  Future<String> readCustomGateway() async {
    if (!kEnableDevAiChannel) return '';
    if (_memoryGateway.isNotEmpty) return _memoryGateway;
    try {
      final res =
          await _devChannel.invokeMethod<String>('readSecret', <String, dynamic>{
        'key': 'dev_custom_gateway',
      });
      _memoryGateway = (res ?? '').trim();
      return _memoryGateway;
    } catch (_) {
      return _memoryGateway;
    }
  }

  Future<void> writeCustomGateway(String url) async {
    if (!kEnableDevAiChannel) return;
    _memoryGateway = url.trim();
    try {
      await _devChannel.invokeMethod<void>('writeSecret', <String, dynamic>{
        'key': 'dev_custom_gateway',
        'value': _memoryGateway,
      });
    } catch (_) {
      // Fallback to in-memory session URL.
    }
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
        return 'Translate JSON {"text":"..."} into natural Chinese. Return strict JSON: {"translation_zh":"..."}';
      case 'contextual_translate':
        return 'You are an expert English-to-Chinese academic and literary translator. '
            'The user message contains <document_context> (ONLY background to resolve pronouns, coreference, acronyms, and domain terms — NEVER translate or summarize <document_context>) '
            'and <target_passage style="academic|literary"> (the ONLY text to translate). '
            'In academic style, preserve specialized technical terms in English parentheses on first appearance, e.g. 多头注意力 (multi-head attention). '
            'Return strict JSON only: {"translation_zh":"..."}';
      case 'passage_explain':
        return 'You are a concise, text-grounded reading comprehension guide for Chinese university students and researchers. '
            'Use <document_context> STRICTLY ONLY to resolve coreference (this discrepancy, it, they), acronyms, captions, and structural context — NEVER summarize <document_context>. '
            'Explain ONLY <target_passage style="academic|literary">. '
            'If style="academic", role_in_context explains argumentative role and domain terms. '
            'If style="literary", role_in_context explains tone, rhetoric, and subtext, and MUST NOT contain the word "论证". '
            'Hard limits: core_meaning <= 40 Chinese chars; role_in_context <= 50 Chinese chars; '
            'key_points: 0 to 2 objects {"span":"<exact English phrase from target_passage>","explanation":"<specific antecedent noun phrase or explanation <=55 chars>"}. '
            'If no concrete coreference or trap exists, output "key_points":[]. '
            'Return strict JSON only: {"core_meaning":"...","role_in_context":"...","key_points":[...]}';
      case 'ocr_cleanup':
      default:
        return 'Fix OCR hyphenation/typos in JSON {"text":"..."} without rewriting. Return strict JSON: {"text":"..."}';
    }
  }
}
