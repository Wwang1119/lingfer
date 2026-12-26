import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/features/library/ui/add_content_sheet.dart';
import 'package:lingfer/shared/widgets/ios_pull_down_menu.dart';

class _Menu {
  _Menu(this.tester);
  final WidgetTester tester;
  TestDefaultBinaryMessenger get messenger =>
      tester.binding.defaultBinaryMessenger;
  final navigator = GlobalKey<NavigatorState>();
  final enabled = ValueNotifier(true);
  final active = ValueNotifier(true);
  final results = <String>[];
  final visibility = <bool>[];
  final updates = <Map<Object?, Object?>>[];
  final anchor = GlobalKey();
  final created = Completer<void>();
  bool waitForCreation = false;
  Future<bool?> Function() reply = () async => true;
  late MethodChannel ch;
  int get revision => updates.last['revision']! as int;
  Future<void> show() async {
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, (
      call,
    ) async {
      if (call.method == 'create') {
        final args = call.arguments as Map;
        expect(args['viewType'], 'lingfer/ios_pull_down_menu');
        ch = MethodChannel('lingfer/ios_pull_down_menu_${args["id"]}');
        messenger.setMockMethodCallHandler(ch, (request) async {
          expect(request.method, 'updateConfig');
          updates.add(request.arguments as Map<Object?, Object?>);
          return reply();
        });
        if (waitForCreation) await created.future;
      }
      return null;
    });
    await tester.pumpWidget(
      MaterialApp(
        navigatorKey: navigator,
        theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.light),
        home: Scaffold(
          body: ListenableBuilder(
            listenable: Listenable.merge([enabled, active]),
            builder: (context, _) => TickerMode(
              enabled: active.value,
              child: SizedBox(
                key: anchor,
                width: 140,
                height: 48,
                child: IosPullDownMenuAnchor(
                  accessibilityLabel: LingferStrings.addContent,
                  enabled: enabled.value,
                  sections: buildBookshelfNativeMenuSections(),
                  onMenuVisibilityChanged: visibility.add,
                  onSelected: results.add,
                  onFallbackTap: () async {
                    final selection = await showBookshelfAddMenu(
                      context: context,
                      anchorKey: anchor,
                    );
                    if (selection != null) results.add(selection.name);
                  },
                  child: const Text('open'),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.pump();
    await tester.pump();
  }

  Future<void> event(
    bool visible, {
    int token = 1,
    int? version,
    Object? id,
  }) async {
    await messenger.handlePlatformMessage(
      ch.name,
      const StandardMethodCodec().encodeMethodCall(
        MethodCall('onMenuVisibilityChanged', {
          'visible': visible,
          'presentation': token,
          'revision': version ?? revision,
          'selectedId': id,
        }),
      ),
      (data) {},
    );
    await tester.pump();
  }

  Future<void> close() async {
    if (!created.isCompleted) created.complete();
    await tester.pumpWidget(const SizedBox());
    messenger.setMockMethodCallHandler(ch, null);
    messenger.setMockMethodCallHandler(SystemChannels.platform_views, null);
    enabled.dispose();
    active.dispose();
  }
}

void _ios(String label, Future<void> Function(WidgetTester, _Menu) test) {
  testWidgets(label, (tester) async {
    debugDefaultTargetPlatformOverride = TargetPlatform.iOS;
    debugForceNativeIosPullDownMenu = true;
    final menu = _Menu(tester);
    try {
      await test(tester, menu);
    } finally {
      debugDefaultTargetPlatformOverride = null;
      debugForceNativeIosPullDownMenu = null;
      await menu.close();
    }
  });
}

void main() {
  _ios('only the latest opened presentation may select one advertised action', (
    tester,
    m,
  ) async {
    await m.show();
    expect(m.updates, hasLength(1));
    expect(m.updates.last['enabled'], true);
    await m.event(false, id: 'cameraOcr');
    await m.event(true);
    await m.event(true);
    await m.event(false, id: 'unknown');
    await m.event(true, token: 2);
    await m.event(false, token: 1, id: 'cameraOcr');
    expect(m.results, isEmpty);
    await m.event(false, token: 2, id: 'pickPhotos');
    await m.event(false, token: 2, id: 'cameraOcr');
    await m.event(true, token: 3);
    await m.event(false, token: 3, id: 42);
    expect(m.visibility, [true, false, true, false, true, false]);
    expect(m.results, ['pickPhotos']);
  });
  _ios(
    'closing after switching tabs, disabling or covering the page cannot dispatch',
    (tester, m) async {
      await m.show();
      for (final toggle in [m.active, m.enabled]) {
        final version = m.revision;
        await m.event(true, token: version);
        toggle.value = false;
        await tester.pump();
        expect(m.updates.last['enabled'], false);
        expect(m.visibility.last, false);
        toggle.value = true;
        await tester.pump();
        expect(m.updates.last['enabled'], true);
        await m.event(false, token: version, version: version, id: 'cameraOcr');
      }
      final before = m.revision;
      await m.event(true, token: before);
      unawaited(
        showDialog<void>(
          context: tester.element(find.byType(Scaffold)),
          builder: (_) => const AlertDialog(title: Text('next')),
        ),
      );
      await tester.pumpAndSettle();
      expect(m.updates.last['enabled'], false);
      await m.event(false, token: before, version: before, id: 'cameraOcr');
      m.navigator.currentState!.pop();
      await tester.pumpAndSettle();
      expect(m.results, isEmpty);
      await m.event(true, token: 100);
      await m.event(false, token: 100, id: 'browseCatalog');
      expect(m.results, ['browseCatalog']);
    },
  );
  _ios(
    'a stale negative acknowledgement cannot replace a working native menu',
    (tester, m) async {
      final first = Completer<bool>();
      m.reply = () => first.future;
      await m.show();
      m.reply = () async => true;
      m.enabled.value = false;
      await tester.pump();
      first.complete(false);
      m.enabled.value = true;
      await tester.pump();
      await tester.pump(const Duration(seconds: 3));
      expect(find.byType(UiKitView), findsOneWidget);
      await m.event(true);
      await m.event(false, id: 'importFile');
      expect(m.results, ['importFile']);
    },
  );
  for (final wait in [true, false]) {
    _ios(
      'fallback keeps all four choices when ${wait ? "creation stalls" : "channel is lost"}',
      (tester, m) async {
        m.waitForCreation = wait;
        m.reply = () async => throw PlatformException(code: 'unavailable');
        await m.show();
        await tester.pump(const Duration(seconds: 3));
        if (wait) {
          m.created.complete();
          await tester.pump();
          expect(m.updates, isEmpty);
        }
        expect(find.byType(UiKitView), findsNothing);
        expect(
          find.bySemanticsLabel(LingferStrings.addContent),
          findsOneWidget,
        );
        await tester.tap(find.text('open'));
        await tester.pumpAndSettle();
        for (final label in [
          LingferStrings.p1ImportFile,
          LingferStrings.p1CameraOcr,
          LingferStrings.p1PickPhotos,
          LingferStrings.p1CuratedBooks,
        ]) {
          expect(find.text(label), findsOneWidget);
        }
        await tester.tap(find.text(LingferStrings.p1PickPhotos));
        await tester.pumpAndSettle();
        expect(m.results, ['pickPhotos']);
      },
    );
  }
}
