import 'package:flutter/cupertino.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/ai/ai_dev_channel.dart';
import '../../../shared/widgets/widgets.dart';

/// Developer/internal-test sheet for configuring DeepSeek proxy or direct credentials (`Phase C3` & `AI1`).
/// Unified enablement across entry, UI panel, and native Keychain / AndroidKeyStore:
/// active ONLY when [kEnableDevAiChannel] (`kDebugMode || LINGFER_DEV_CHANNEL=true`) is `true`;
/// disabled and tree-shaken in standard production `--release` builds.
class DevAiConfigSheet extends StatefulWidget {
  const DevAiConfigSheet({super.key});

  @override
  State<DevAiConfigSheet> createState() => _DevAiConfigSheetState();
}

class _DevAiConfigSheetState extends State<DevAiConfigSheet> {
  final TextEditingController _gatewayController = TextEditingController();
  final TextEditingController _proxySecretController = TextEditingController();
  final TextEditingController _keyController = TextEditingController();
  final TextEditingController _modelController = TextEditingController();
  final DebugAiCredentialStore _store = const DebugAiCredentialStore();
  DevGatewayProtocol _protocol = DevGatewayProtocol.auto;

  @override
  void initState() {
    super.initState();
    _loadCurrent();
  }

  Future<void> _loadCurrent() async {
    if (!kEnableDevAiChannel) return;
    final creds = await _store.readAll();
    if (mounted) {
      setState(() {
        _gatewayController.text = creds.customGateway;
        _proxySecretController.text = creds.proxyAppSecret;
        _keyController.text = creds.deepSeekApiKey;
        _modelController.text = creds.modelName;
        _protocol = creds.protocol;
      });
    }
  }

  Future<void> _save() async {
    if (!kEnableDevAiChannel) return;
    await _store.writeCustomGateway(_gatewayController.text);
    await _store.writeProxyAppSecret(_proxySecretController.text);
    await _store.writeDeepSeekKey(_keyController.text);
    await _store.writeModelName(_modelController.text);
    await _store.writeProtocol(_protocol);
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  @override
  void dispose() {
    _gatewayController.dispose();
    _proxySecretController.dispose();
    _keyController.dispose();
    _modelController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (!kEnableDevAiChannel) {
      return const SizedBox.shrink();
    }
    final palette = LingferAppTheme.paletteOf(context);
    return LingferBottomSheetShell(
      title: '内测 AI 连接配置',
      maxHeightFactor: 0.86,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              '仅开发与内测包可见（凭据经本机 Keychain / KeyStore 加密保存，正式上架包自动关闭此入口）。',
              style: TextStyle(
                color: palette.inkSecondary,
                fontSize: LingferTokens.fontSizeCaption,
                height: 1.42,
              ),
            ),
            const SizedBox(height: LingferTokens.space12),
            CupertinoSlidingSegmentedControl<DevGatewayProtocol>(
              groupValue: _protocol,
              onValueChanged: (next) {
                if (next != null) setState(() => _protocol = next);
              },
              children: const <DevGatewayProtocol, Widget>{
                DevGatewayProtocol.auto: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6),
                  child: Text('自动', style: TextStyle(fontSize: 12)),
                ),
                DevGatewayProtocol.v2Proxy: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6),
                  child: Text('v2 代理', style: TextStyle(fontSize: 12)),
                ),
                DevGatewayProtocol.legacyMessagesProxy: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6),
                  child: Text('旧版代理', style: TextStyle(fontSize: 12)),
                ),
                DevGatewayProtocol.directDeepSeek: Padding(
                  padding: EdgeInsets.symmetric(horizontal: 6),
                  child: Text('直连', style: TextStyle(fontSize: 12)),
                ),
              },
            ),
            const SizedBox(height: LingferTokens.space12),
            CupertinoTextField(
              key: const Key('dev_ai_gateway_input'),
              controller: _gatewayController,
              placeholder: '代理或网关 URL（如 https://.../v1/ai）',
              padding: const EdgeInsets.all(LingferTokens.space12),
              style: TextStyle(color: palette.ink),
            ),
            const SizedBox(height: LingferTokens.space12),
            CupertinoTextField(
              key: const Key('dev_ai_proxy_secret_input'),
              controller: _proxySecretController,
              placeholder: '代理访问口令（X-App-Secret，选填）',
              obscureText: true,
              padding: const EdgeInsets.all(LingferTokens.space12),
              style: TextStyle(color: palette.ink),
            ),
            const SizedBox(height: LingferTokens.space12),
            CupertinoTextField(
              key: const Key('dev_ai_direct_key_input'),
              controller: _keyController,
              placeholder: '直连测试密钥（sk-...，仅本地直连时填）',
              obscureText: true,
              padding: const EdgeInsets.all(LingferTokens.space12),
              style: TextStyle(color: palette.ink),
            ),
            const SizedBox(height: LingferTokens.space12),
            CupertinoTextField(
              key: const Key('dev_ai_model_input'),
              controller: _modelController,
              placeholder: '模型名（默认 deepseek-chat，可填实际开通型号）',
              padding: const EdgeInsets.all(LingferTokens.space12),
              style: TextStyle(color: palette.ink),
            ),
            const SizedBox(height: LingferTokens.space16),
            LingferPrimaryButton(
              key: const Key('dev_ai_save_button'),
              label: '保存配置',
              onPressed: _save,
            ),
          ],
        ),
      ),
    );
  }
}
