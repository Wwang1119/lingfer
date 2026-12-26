import 'dart:async';
import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/ai/ai_dev_channel.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/errors/app_error.dart';

import 'development_fixture.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('lingfer/test-development');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  const platform = DebugAiCredentialStore(channel: channel);

  test(
    'a single checked snapshot replaces legacy fields and native failures surface',
    () async {
      final items = {
        'dev_custom_gateway': legacy.customGateway,
        'dev_proxy_app_secret': legacy.proxyAppSecret,
        'dev_gateway_protocol': 'legacyMessagesProxy',
        'dev_deepseek_model': legacy.modelName,
      };
      final operations = <String>[];
      var fail = false;
      messenger.setMockMethodCallHandler(channel, (call) async {
        if (fail) throw PlatformException(code: 'unavailable');
        final key = call.arguments?['key'];
        operations.add('${call.method}-$key');
        switch (call.method) {
          case 'readSecret':
            return items[key] ?? '';
          case 'writeSecret':
            items[key as String] = call.arguments['value'] as String;
          case 'clearAll':
            items.clear();
        }
        return null;
      });
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final migrated = await platform.readAll();
      expect(migrated.customGateway, legacy.customGateway);
      expect(migrated.proxyAppSecret, legacy.proxyAppSecret);
      expect(migrated.modelName, legacy.modelName);
      expect(migrated.protocol, DevGatewayProtocol.legacyMessagesProxy);
      expect(operations.any((item) => item.contains('api_key')), isFalse);
      items['dev_gateway_protocol'] = 'directDeepSeek';
      expect((await platform.readAll()).customGateway, isEmpty);
      operations.clear();
      await platform.writeAll(proxy);
      expect(operations, ['writeSecret-${DebugAiCredentialStore.snapshot}']);
      expect((await platform.readAll()).encode(), proxy.encode());
      fail = true;
      await expectLater(
        platform.writeAll(legacy),
        throwsA(isA<PlatformException>()),
      );
      await expectLater(platform.readAll(), throwsA(isA<PlatformException>()));
      fail = false;
      expect((await platform.readAll()).encode(), proxy.encode());
      items[DebugAiCredentialStore.snapshot] = 'invalid fixture';
      await expectLater(platform.readAll(), throwsFormatException);
      await platform.clear();
      expect(items, isEmpty);
    },
  );

  test(
    'development proxies require an HTTPS destination and a separate client token',
    () async {
      for (final gateway in [
        '',
        'http://example.test/',
        'https://user:pw@example.test/',
        'https://example.test/?token=fixture',
        'https://example.test/#frag',
        'https://example.test:65536/path',
        'https://api.deepseek.com/chat/completions',
        'https://example.test/has spaces',
      ]) {
        expect(
          DevAiCredentials(
            customGateway: gateway,
            proxyAppSecret: 'test',
          ).issue,
          DeveloperProxyIssue.gateway,
        );
      }
      for (final secret in [
        '',
        'sk-development',
        'SK_invalid',
        'abc\nxyz',
        'two words',
      ]) {
        final invalid = DevAiCredentials(
          customGateway: proxy.customGateway,
          proxyAppSecret: secret,
        );
        expect(invalid.issue, DeveloperProxyIssue.credential);
        await expectLater(platform.writeAll(invalid), throwsFormatException);
      }
      expect(proxy.effectiveProtocol, DevGatewayProtocol.v2Proxy);
      expect(legacy.effectiveProtocol, DevGatewayProtocol.legacyMessagesProxy);
      expect(
        const DevAiCredentials(
          customGateway: 'https://example.test/v1/ai/',
        ).effectiveProtocol,
        DevGatewayProtocol.v2Proxy,
      );
      expect(
        const DevAiCredentials(
          customGateway: 'https://example.test/proxy',
          protocol: DevGatewayProtocol.v2Proxy,
        ).effectiveProtocol,
        DevGatewayProtocol.v2Proxy,
      );
    },
  );

  late AppDatabase db;
  late DevelopmentFixture store;
  late List<http.Request> requests;
  setUp(() {
    db = AppDatabase.inMemory();
    store = DevelopmentFixture();
    requests = [];
  });
  tearDown(() => db.close());
  AiClient make({String url = '', String token = '', Completer<void>? wait}) {
    final client = AiClient(
      vocabDao: db.vocabDao,
      devStore: store,
      proxyUrl: url,
      appSecret: token,
      fixedInstallId: 'synthetic',
      httpClient: MockClient((request) async {
        requests.add(request);
        await wait?.future;
        final response = {'translation_zh': 'result-${requests.length}'};
        final result = request.url.host == 'legacy.test'
            ? {
                'choices': [
                  {
                    'message': {'content': jsonEncode(response)},
                  },
                ],
              }
            : response;
        return http.Response.bytes(utf8.encode(jsonEncode(result)), 200);
      }),
    );
    addTearDown(client.dispose);
    return client;
  }

  final blocked = throwsA(
    isA<LingferError>().having(
      (e) => e.kind,
      'kind',
      LingferErrorKind.unconfiguredAi,
    ),
  );

  test(
    'opening, saving, restarting or dismissing never grants network access',
    () async {
      final ai = make();
      expect(await ai.hasActiveEndpoint(), isFalse);
      await expectLater(ai.translate(text: 'one'), blocked);
      expect(store.reads, 0);
      expect(
        (await ai.loadDeveloperProxy()).customGateway,
        proxy.customGateway,
      );
      await ai.saveDeveloperProxy(proxy);
      await ai.saveDeveloperProxy(proxy, confirmed: () => false);
      await expectLater(ai.translate(text: 'one'), blocked);
      await ai.saveDeveloperProxy(proxy, confirmed: () => true);
      expect(ai.isConfigured, isTrue);
      final next = make();
      expect(await next.hasActiveEndpoint(), isFalse);
      expect(store.reads, 1);
      expect(requests, isEmpty);
    },
  );

  test(
    'compiled service selection cannot be changed by developer storage',
    () async {
      for (final token in ['', 'official']) {
        final ai = make(url: 'https://api.lingfer.cn/v1/ai', token: token);
        expect(ai.canConfigureDeveloperProxy, isFalse);
        await ai.loadDeveloperProxy();
        await expectLater(
          ai.saveDeveloperProxy(legacy, confirmed: () => true),
          throwsStateError,
        );
        await expectLater(ai.translate(text: 'official'), blocked);
      }
      expect(store.reads, 0);
      expect(requests, isEmpty);
    },
  );

  test(
    'both protocols use client headers and keep cache identities separate',
    () async {
      final ai = make();
      Future<String> send() => ai.translate(text: 'same text');
      await ai.saveDeveloperProxy(proxy, confirmed: () => true);
      expect(await send(), 'result-1');
      expect(await send(), 'result-1');
      expect(jsonDecode(requests.single.body)['task'], 'translate');
      expect(requests.single.headers['X-App-Secret'], proxy.proxyAppSecret);
      await ai.saveDeveloperProxy(legacy, confirmed: () => true);
      expect(await send(), 'result-2');
      final wire = jsonDecode(requests.last.body);
      expect(wire['messages'], hasLength(2));
      expect(wire['model'], legacy.modelName);
      expect(requests.last.headers['X-App-Secret'], legacy.proxyAppSecret);
      expect(
        requests.every(
          (r) =>
              !r.headers.containsKey('Authorization') &&
              r.headers['X-Install-Id'] == 'synthetic' &&
              !r.followRedirects,
        ),
        isTrue,
      );
      ai.stopDeveloperProxy();
      await expectLater(send(), blocked);
      final standard = make(
        url: 'https://api.lingfer.cn/v1/ai',
        token: 'standard',
      );
      standard.allowAliyunForSession(true);
      expect(await standard.translate(text: 'same text'), 'result-3');
      expect(requests, hasLength(3));
    },
  );

  test(
    'pending activation cannot override stop, clear, dismissal or failed write',
    () async {
      final ai = make();
      store.gate = Completer<void>();
      final pending = ai.saveDeveloperProxy(proxy, confirmed: () => true);
      await expectLater(ai.saveDeveloperProxy(legacy), throwsStateError);
      ai.stopDeveloperProxy();
      store.gate!.complete();
      await pending;
      expect(ai.isConfigured, isFalse);
      await ai.saveDeveloperProxy(proxy, confirmed: () => true);
      expect(ai.isConfigured, isTrue);
      store.unwritable = true;
      await expectLater(
        ai.saveDeveloperProxy(legacy, confirmed: () => true),
        throwsStateError,
      );
      expect(store.stored.customGateway, proxy.customGateway);
      expect(ai.isConfigured, isFalse);
      store.unwritable = false;
      await ai.saveDeveloperProxy(proxy, confirmed: () => true);
      await ai.clearLocalCache();
      expect(ai.isConfigured, isFalse);
      await ai.clearDeveloperProxy();
      expect(store.clears, 1);
    },
  );

  test(
    'stopping an active developer request prevents caching and retries',
    () async {
      final wait = Completer<void>();
      final ai = make(wait: wait);
      await ai.saveDeveloperProxy(proxy, confirmed: () => true);
      final response = expectLater(ai.translate(text: 'late'), blocked);
      for (var i = 0; i < 30 && requests.isEmpty; i++) {
        await Future<void>.delayed(const Duration(milliseconds: 2));
      }
      expect(requests, hasLength(1));
      ai.stopDeveloperProxy();
      wait.complete();
      await response;
      expect(requests, hasLength(1));
      expect(await ai.watchCacheCount().first, 0);
    },
  );
}
