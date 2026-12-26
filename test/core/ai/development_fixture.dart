import 'dart:async';

import 'package:lingfer/core/ai/ai_dev_channel.dart';

const proxy = DevAiCredentials(
  customGateway: 'https://proxy.test/v1/ai',
  proxyAppSecret: 'client-only',
);
const legacy = DevAiCredentials(
  customGateway: 'https://legacy.test/messages',
  proxyAppSecret: 'older-client',
  modelName: 'test-model',
);

class DevelopmentFixture extends DebugAiCredentialStore {
  DevAiCredentials stored = proxy;
  Completer<void>? gate;
  int reads = 0, writes = 0, clears = 0;
  bool unreadable = false, unwritable = false;

  @override
  Future<DevAiCredentials> readAll() async {
    reads++;
    if (unreadable) throw StateError('read fixture');
    return stored;
  }

  @override
  Future<void> writeAll(DevAiCredentials credentials) async {
    writes++;
    await gate?.future;
    if (unwritable) throw StateError('write fixture');
    stored = credentials;
  }

  @override
  Future<void> clear() async {
    clears++;
    if (unwritable) throw StateError('clear fixture');
    stored = const DevAiCredentials();
  }
}
