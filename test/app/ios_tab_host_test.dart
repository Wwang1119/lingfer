import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/features/settings/data/reading_prefs.dart';
import 'package:lingfer/shared/widgets/floating_capsule_nav_bar.dart';
import 'package:lingfer/shared/widgets/ios_native_bottom_bar.dart';

class _Host {
  _Host(this.tester);
  final WidgetTester tester;
  TestDefaultBinaryMessenger get messenger =>
      tester.binding.defaultBinaryMessenger;
  final tabs = <int>[];
  final channels = <MethodChannel>[];
  final updates = <Map<Object?, Object?>>[];
  final current = ValueNotifier(0);
  final badge = ValueNotifier(172);
  final nav = GlobalKey<NavigatorState>();
  final palette = ValueNotifier(LingferThemeKind.light);
  Future<bool?> Function() reply = () async => true;
  Future<void> Function()? holdCreate;

  Future<void> show({
    IosBottomBarMode mode = IosBottomBarMode.nativeGlass,
  }) async {
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
      call,
    ) async {
      if (call.method == 'create') {
        final args = call.arguments as Map;
        expect(args['viewType'], 'lingfer/ios_bottom_tab_bar');
        final channel = MethodChannel(
          'lingfer/ios_bottom_tab_bar_${args["id"]}',
        );
        channels.add(channel);
        messenger.setMockMethodCallHandler(channel, (call) async {
          expect(call.method, 'updateState');
          updates.add(call.arguments as Map<Object?, Object?>);
          return reply();
        });
        await holdCreate?.call();
      }
      return null;
    });
    await tester.pumpWidget(
      ValueListenableBuilder(
        valueListenable: palette,
        builder: (context, kind, child) => MaterialApp(
          navigatorKey: nav,
          themeAnimationDuration: Duration.zero,
          theme: LingferAppTheme.buildMaterialTheme(kind),
          home: Scaffold(
            bottomNavigationBar: ListenableBuilder(
              listenable: Listenable.merge([current, badge]),
              builder: (context, _) => IosTabHost(
                mode: mode,
                currentIndex: current.value,
                vocabBadgeCount: badge.value,
                onTap: (i) {
                  tabs.add(i);
                  current.value = i;
                },
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Future<void> tap(
    Object? index, {
    int? view,
    String name = 'onTabSelected',
  }) async {
    await messenger.handlePlatformMessage(
      channels[view ?? channels.length - 1].name,
      const StandardMethodCodec().encodeMethodCall(MethodCall(name, index)),
      (result) {},
    );
    await tester.pump();
  }

  Future<void> close() async {
    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
    for (final channel in channels) {
      messenger.setMockMethodCallHandler(channel, null);
    }
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
    current.dispose();
    badge.dispose();
    palette.dispose();
  }
}

void _iosTest(String name, Future<void> Function(WidgetTester, _Host) run) {
  testWidgets(name, (tester) async {
    final host = _Host(tester);
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    try {
      await run(tester, host);
    } finally {
      debugDefaultTargetPlatformOverride = null;
      await host.close();
    }
  });
}

void main() {
  _iosTest(
    'UIKit ignores invalid and obscured taps then restores the real badge',
    (tester, host) async {
      await host.show(mode: IosBottomBarMode.systemTabBar);
      expect(host.updates.last, {
        'mode': IosBottomBarMode.systemTabBar.code,
        'selectedIndex': 0,
        'badgeCount': 172,
        'themeKind': 'light',
        'isRouteCurrent': true,
      });
      for (final invalid in [null, -1, 3, 1.0, '2']) {
        await host.tap(invalid);
      }
      await host.tap(1, name: 'unknown');
      expect(host.tabs, isEmpty);
      await host.tap(2);
      expect(host.tabs, [2]);
      expect(host.updates.last['selectedIndex'], 2);
      unawaited(
        showDialog<void>(
          context: tester.element(find.byType(Scaffold)),
          builder: (_) => const AlertDialog(title: Text('dialog')),
        ),
      );
      await tester.pumpAndSettle();
      expect(host.updates.last['isRouteCurrent'], false);
      await host.tap(1);
      expect(host.tabs, [2]);
      host.badge.value = -1;
      host.nav.currentState!.pop();
      await tester.pumpAndSettle();
      expect(host.updates.last['badgeCount'], 0);
      expect(host.updates.last['isRouteCurrent'], true);
      await host.tap(1);
      expect(host.tabs, [2, 1]);
      host.palette.value = LingferThemeKind.dark;
      await tester.pumpAndSettle();
      expect(host.updates.last['themeKind'], 'dark');
      expect(host.channels, hasLength(1));
    },
  );
  _iosTest('a newer confirmed update wins over a late failure', (
    tester,
    host,
  ) async {
    final answer = Completer<bool>();
    host.reply = () => answer.future;
    await host.show();
    host.reply = () async => true;
    host.current.value = 2;
    await tester.pump();
    final count = host.updates.length;
    answer.complete(false);
    await tester.pump();
    await tester.pump(const Duration(seconds: 3));
    expect(host.updates, hasLength(count));
    expect(host.updates.last['selectedIndex'], 2);
    expect(host.channels, hasLength(1));
    expect(find.byType(UiKitView), findsOneWidget);
  });
  _iosTest(
    'the second view can attach and the retired channel cannot switch tabs',
    (tester, host) async {
      host.reply = () async => host.channels.length > 1;
      await host.show();
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump();
      await tester.pump();
      expect(host.channels, hasLength(2));
      expect(host.updates, hasLength(3));
      await host.tap(1, view: 0);
      await host.tap(2);
      expect(host.tabs, [2]);
      expect(host.updates.last['selectedIndex'], 2);
    },
  );
  _iosTest('a repeatedly detached native view leaves a working Flutter bar', (
    tester,
    host,
  ) async {
    host.reply = () async => throw PlatformException(code: 'detached');
    await host.show();
    for (var i = 0; i < 2; i++) {
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump();
      await tester.pump();
    }
    expect(host.channels, hasLength(2));
    expect(host.updates, hasLength(4));
    expect(find.byType(UiKitView), findsNothing);
    expect(find.byType(FloatingCapsuleNavBar), findsOneWidget);
    expect(find.bySemanticsLabel('生词，今天待复习 172 个词'), findsOneWidget);
    await host.tap(1);
    await tester.tap(find.text(LingferStrings.tabSettings));
    await tester.pumpAndSettle();
    expect(host.tabs, [2]);
    expect(
      tester.widget<IosTabHost>(find.byType(IosTabHost)).mode,
      IosBottomBarMode.nativeGlass,
    );
  });
  _iosTest('a silent method channel cannot block navigation forever', (
    tester,
    host,
  ) async {
    final answer = Completer<bool>();
    host.reply = () => answer.future;
    await host.show();
    for (var i = 0; i < 2; i++) {
      await tester.pump(const Duration(milliseconds: 810));
      await tester.pump(const Duration(milliseconds: 150));
      await tester.pump(const Duration(milliseconds: 810));
      await tester.pump();
      await tester.pump();
    }
    answer.complete(true);
    await tester.pump();
    expect(host.channels, hasLength(2));
    expect(find.byType(FloatingCapsuleNavBar), findsOneWidget);
  });
  _iosTest('late platform creation is discarded after the bounded recovery', (
    tester,
    host,
  ) async {
    final create = Completer<void>();
    host.holdCreate = () => create.future;
    await host.show();
    for (var i = 0; i < 2; i++) {
      await tester.pump(const Duration(seconds: 2));
      await tester.pump();
    }
    create.complete();
    await tester.pump();
    await tester.pump();
    expect(host.channels, hasLength(2));
    expect(host.updates, isEmpty);
    expect(find.byType(FloatingCapsuleNavBar), findsOneWidget);
  });
}
