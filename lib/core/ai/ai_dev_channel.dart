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
      case 'ocr_cleanup':
      default:
        return 'Fix OCR hyphenation/typos in JSON {"text":"..."} without rewriting. Return strict JSON: {"text":"..."}';
    }
  }
}
