import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/developer_strings.dart';
import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/ai/ai_client.dart';
import '../../../core/ai/ai_dev_channel.dart';
import '../../../shared/widgets/widgets.dart';
import 'settings_option_controls.dart';

enum _Change { save, connect, clear }

class DevAiConfigSheet extends ConsumerStatefulWidget {
  const DevAiConfigSheet({super.key});
  @override
  ConsumerState<DevAiConfigSheet> createState() => _DevAiConfigSheetState();
}

class _DevAiConfigSheetState extends ConsumerState<DevAiConfigSheet> {
  final _gateway = TextEditingController();
  final _secret = TextEditingController();
  final _model = TextEditingController();
  late final AiClient _client;
  DevGatewayProtocol _protocol = DevGatewayProtocol.auto;
  DevAiCredentials? _stored;
  bool _loading = false, _saving = false, _readFailed = false;
  String? _error;

  bool get _current =>
      mounted && identical(ref.read(aiClientProvider), _client);
  bool get _usesModel =>
      DevAiCredentials(
        customGateway: _gateway.text.trim(),
        protocol: _protocol,
      ).effectiveProtocol ==
      DevGatewayProtocol.legacyMessagesProxy;
  bool get _reuse =>
      _stored?.customGateway == _gateway.text.trim() &&
      _stored?.proxyAppSecret.isNotEmpty == true;

  @override
  void initState() {
    super.initState();
    _client = ref.read(aiClientProvider);
    if (_client.canConfigureDeveloperProxy) _load();
  }

  @override
  void dispose() {
    _gateway.dispose();
    _secret.dispose();
    _model.dispose();
    super.dispose();
  }

  Future<void> _load() async {
    if (_loading || _saving) return;
    setState(() {
      _loading = true;
      _readFailed = false;
      _error = null;
    });
    try {
      final stored = await _client.loadDeveloperProxy();
      if (!_current) return;
      _stored = stored;
      _gateway.text = stored.customGateway;
      _model.text = stored.modelName;
      _protocol = stored.protocol;
    } catch (_) {
      if (_current) _readFailed = true;
    } finally {
      if (_current) setState(() => _loading = false);
    }
  }

  Future<void> _apply(_Change action) async {
    if (_loading ||
        _saving ||
        !_current ||
        ModalRoute.of(context)?.isCurrent != true) {
      return;
    }
    final clear = action == _Change.clear;
    final connect = action == _Change.connect;
    final credentials = DevAiCredentials(
      customGateway: _gateway.text.trim(),
      proxyAppSecret: _reuse && _secret.text.isEmpty
          ? _stored!.proxyAppSecret
          : _secret.text.trim(),
      protocol: _protocol,
      modelName: _usesModel ? _model.text.trim() : '',
    );
    if (!clear && credentials.issue != null) {
      setState(
        () => _error = switch (credentials.issue!) {
          DeveloperProxyIssue.gateway => LingferDeveloperStrings.urlInvalid,
          DeveloperProxyIssue.credential =>
            LingferDeveloperStrings.credentialInvalid,
          DeveloperProxyIssue.model => LingferDeveloperStrings.modelInvalid,
        },
      );
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    try {
      if (connect || clear) {
        final revision = _client.consentRevision.value;
        final approved = await showLingferPlatformAlertDialog(
          context: context,
          title: clear
              ? LingferDeveloperStrings.remove
              : LingferDeveloperStrings.consent,
          message: clear
              ? LingferDeveloperStrings.removeInfo
              : LingferDeveloperStrings.disclosure(credentials.customGateway),
          confirmLabel: clear
              ? LingferDeveloperStrings.clear
              : LingferDeveloperStrings.confirm,
          cancelLabel: LingferStrings.cancel,
          isDestructive: clear,
        );
        if (approved != true ||
            !mounted ||
            !_current ||
            _client.consentRevision.value != revision ||
            ModalRoute.of(context)?.isCurrent != true) {
          return;
        }
      }
      if (clear) {
        await _client.clearDeveloperProxy();
      } else {
        await _client.saveDeveloperProxy(
          credentials,
          confirmed: connect
              ? () =>
                    mounted &&
                    _current &&
                    ModalRoute.of(context)?.isCurrent == true
              : null,
        );
      }
      if (mounted && _current && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      }
    } catch (_) {
      if (_current) _error = LingferDeveloperStrings.writeFailed;
    } finally {
      if (_current) setState(() => _saving = false);
    }
  }

  Widget _note(String text, {bool error = false}) {
    final palette = LingferAppTheme.paletteOf(context);
    return Semantics(
      liveRegion: error,
      child: Text(
        text,
        style: TextStyle(
          color: error ? palette.danger : palette.inkSecondary,
          fontSize: LingferTokens.fontSizeCaption,
          height: 1.5,
        ),
      ),
    );
  }

  Widget _field(
    String key,
    String label,
    TextEditingController controller, {
    bool secret = false,
    bool gateway = false,
    String? placeholder,
  }) {
    final palette = LingferAppTheme.paletteOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        _note(label),
        const SizedBox(height: LingferTokens.space4),
        Semantics(
          label: label,
          child: CupertinoTextField(
            key: Key(key),
            controller: controller,
            enabled: !_saving,
            obscureText: secret,
            autocorrect: false,
            enableSuggestions: false,
            enableIMEPersonalizedLearning: false,
            smartDashesType: SmartDashesType.disabled,
            smartQuotesType: SmartQuotesType.disabled,
            keyboardType: gateway
                ? TextInputType.url
                : TextInputType.visiblePassword,
            placeholder: placeholder,
            placeholderStyle: TextStyle(
              color: palette.inkSecondary,
              fontFamily: LingferTokens.glossFontFamily,
            ),
            textDirection: TextDirection.ltr,
            padding: const EdgeInsets.all(LingferTokens.space12),
            style: TextStyle(
              color: palette.ink,
              fontFamily: LingferTokens.glossFontFamily,
            ),
            onChanged: (_) {
              if (gateway) _secret.clear();
              if (_error != null || gateway) setState(() => _error = null);
            },
          ),
        ),
      ],
    );
  }

  List<Widget> _form() => [
    _note(LingferDeveloperStrings.intro),
    SettingsAdaptiveOptionBar<DevGatewayProtocol>(
      value: _protocol,
      options: const [
        (DevGatewayProtocol.auto, LingferDeveloperStrings.auto),
        (DevGatewayProtocol.v2Proxy, LingferDeveloperStrings.current),
        (
          DevGatewayProtocol.legacyMessagesProxy,
          LingferDeveloperStrings.legacy,
        ),
      ],
      onChanged: (next) {
        if (!_saving) {
          setState(() {
            _protocol = next;
            _error = null;
          });
        }
      },
    ),
    _field(
      'dev_ai_gateway_input',
      LingferDeveloperStrings.gateway,
      _gateway,
      gateway: true,
      placeholder: 'https://…/v1/ai',
    ),
    _field(
      'dev_ai_proxy_secret_input',
      LingferDeveloperStrings.credential,
      _secret,
      secret: true,
      placeholder: _reuse ? LingferDeveloperStrings.reuse : null,
    ),
    if (_usesModel)
      _field('dev_ai_model_input', LingferDeveloperStrings.model, _model),
    if (_error != null) _note(_error!, error: true),
    LingferPrimaryButton(
      key: const Key('dev_ai_save_button'),
      label: LingferDeveloperStrings.save,
      onPressed: _saving ? null : () => _apply(_Change.save),
    ),
    LingferSecondaryButton(
      key: const Key('dev_ai_activate_button'),
      label: LingferDeveloperStrings.connect,
      onPressed: _saving ? null : () => _apply(_Change.connect),
    ),
  ];

  @override
  Widget build(BuildContext context) {
    if (!kEnableDevAiChannel) return const SizedBox.shrink();
    final active = identical(ref.watch(aiClientProvider), _client);
    final fields = <Widget>[
      if (!active)
        _note(LingferLookupStrings.profileChanged)
      else if (_loading)
        const CupertinoActivityIndicator()
      else ...[
        if (_client.canConfigureDeveloperProxy)
          ValueListenableBuilder(
            valueListenable: _client.consentRevision,
            builder: (_, _, _) => _client.developerProxyActive
                ? LingferSecondaryButton(
                    label: LingferDeveloperStrings.stop,
                    onPressed: _client.stopDeveloperProxy,
                  )
                : const SizedBox.shrink(),
          ),
        if (!_client.canConfigureDeveloperProxy)
          _note(LingferDeveloperStrings.configured)
        else if (_readFailed) ...[
          _note(LingferDeveloperStrings.readFailed, error: true),
          LingferPrimaryButton(
            label: LingferStrings.retry,
            onPressed: _saving ? null : _load,
          ),
        ] else
          ..._form(),
        if (_error != null &&
            (_readFailed || !_client.canConfigureDeveloperProxy))
          _note(_error!, error: true),
        LingferSecondaryButton(
          label: LingferDeveloperStrings.clear,
          onPressed: _saving ? null : () => _apply(_Change.clear),
        ),
      ],
      LingferSecondaryButton(
        label: LingferStrings.close,
        onPressed: () {
          if (ModalRoute.of(context)?.isCurrent == true) {
            Navigator.of(context).pop();
          }
        },
      ),
    ];
    return LingferBottomSheetShell(
      title: LingferDeveloperStrings.panel,
      maxHeightFactor: .9,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            for (final (i, field) in fields.indexed) ...[
              if (i != 0) const SizedBox(height: LingferTokens.space12),
              field,
            ],
          ],
        ),
      ),
    );
  }
}
