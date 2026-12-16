import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/ai/ai_dev_channel.dart';
import '../../../shared/widgets/widgets.dart';

/// Debug-only developer sheet for testing DeepSeek API key / custom gateway (`Phase C3`).
/// Never instantiated or compiled into `--release` builds.
class DevAiConfigSheet extends StatefulWidget {
  const DevAiConfigSheet({super.key});

  @override
  State<DevAiConfigSheet> createState() => _DevAiConfigSheetState();
}

class _DevAiConfigSheetState extends State<DevAiConfigSheet> {
  final TextEditingController _keyController = TextEditingController();
  final TextEditingController _gatewayController = TextEditingController();
  final DebugAiCredentialStore _store = const DebugAiCredentialStore();

  @override
  void initState() {
    super.initState();
    _loadCurrent();
  }

  Future<void> _loadCurrent() async {
    if (!kDebugMode) return;
    final k = await _store.readDeepSeekKey();
    final g = await _store.readCustomGateway();
    if (mounted) {
      setState(() {
        _keyController.text = k;
        _gatewayController.text = g;
      });
    }
  }

  Future<void> _save() async {
    if (!kDebugMode) return;
    await _store.writeDeepSeekKey(_keyController.text);
    await _store.writeCustomGateway(_gatewayController.text);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    _keyController.dispose();
    _gatewayController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!kDebugMode) {
      return const SizedBox.shrink();
    }
    final palette = LingferAppTheme.paletteOf(context);
    return LingferBottomSheetShell(
      title: 'Debug DeepSeek 调试通道',
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Text(
            '仅 Debug 包可见（密钥经 AndroidKeyStore / Keychain 加密存储）。',
            style: TextStyle(
              color: palette.inkSecondary,
              fontSize: LingferTokens.fontSizeCaption,
            ),
          ),
          const SizedBox(height: LingferTokens.space12),
          CupertinoTextField(
            controller: _keyController,
            placeholder: 'sk-...',
            obscureText: true,
            padding: const EdgeInsets.all(LingferTokens.space12),
            style: TextStyle(color: palette.ink),
          ),
          const SizedBox(height: LingferTokens.space12),
          CupertinoTextField(
            controller: _gatewayController,
            placeholder: '可选自定义网关 URL（留空默认直连 DeepSeek）',
            padding: const EdgeInsets.all(LingferTokens.space12),
            style: TextStyle(color: palette.ink),
          ),
          const SizedBox(height: LingferTokens.space16),
          LingferPrimaryButton(
            label: '保存调试配置',
            onPressed: _save,
          ),
        ],
      ),
    );
  }
}
