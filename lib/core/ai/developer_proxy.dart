part of 'ai_client.dart';

/// The developer panel is the only place allowed to load a saved proxy.
/// Merely launching the app, opening the panel or saving a draft stays offline.
extension DeveloperProxySession on AiClient {
  bool get canConfigureDeveloperProxy =>
      kEnableDevAiChannel &&
      !_closed &&
      _proxyUrl.isEmpty &&
      _appSecret.isEmpty;
  bool get developerProxyActive =>
      canConfigureDeveloperProxy && _development != null;
  String? get developerDestination => _development?.customGateway;

  Future<DevAiCredentials> loadDeveloperProxy() async {
    if (!canConfigureDeveloperProxy) return const DevAiCredentials();
    return _devStore.readAll();
  }

  void stopDeveloperProxy() {
    if (_closed || (_development == null && !_changingDevelopment)) return;
    _development = null;
    consentRevision.value++;
  }

  /// Activation requires a separate, still-current confirmation. A dismissal,
  /// session reset or account change during storage leaves the proxy inactive.
  Future<void> saveDeveloperProxy(
    DevAiCredentials credentials, {
    bool Function()? confirmed,
  }) async {
    if (!canConfigureDeveloperProxy ||
        _changingDevelopment ||
        credentials.issue != null) {
      throw StateError('Development proxy unavailable');
    }
    stopDeveloperProxy();
    final revision = consentRevision.value;
    _changingDevelopment = true;
    try {
      await _devStore.writeAll(credentials);
      if (!_closed &&
          consentRevision.value == revision &&
          confirmed?.call() == true) {
        _development = credentials;
        consentRevision.value++;
      }
    } finally {
      _changingDevelopment = false;
    }
  }

  Future<void> clearDeveloperProxy() async {
    if (!kEnableDevAiChannel || _closed || _changingDevelopment) {
      throw StateError('Development store unavailable');
    }
    stopDeveloperProxy();
    _changingDevelopment = true;
    try {
      await _devStore.clear();
    } finally {
      _changingDevelopment = false;
    }
  }

  String _cacheVersion(String promptVersion) {
    final proxy = _development;
    if (proxy == null) return promptVersion;
    return jsonEncode([
      'developer-proxy',
      proxy.customGateway,
      proxy.effectiveProtocol.name,
      proxy.effectiveModel,
      promptVersion,
    ]);
  }
}
