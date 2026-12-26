import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/features/reader/ui/reader_toolbar.dart';
import 'package:lingfer/shared/widgets/floating_capsule_nav_bar.dart';

void main() {
  testWidgets(
    'iOS refreshes both translucent surfaces on resume, ignores stale replies and removes listeners',
    (tester) async {
      const channel = MethodChannel('lingfer/ios_accessibility');
      final messenger = tester.binding.defaultBinaryMessenger;
      addTearDown(() => messenger.setMockMethodCallHandler(channel, null));
      final slow = Completer<bool>();
      var reads = 0;
      var reduce = true;
      messenger.setMockMethodCallHandler(channel, (call) async {
        expect(call.method, 'isReduceTransparencyEnabled');
        if (++reads <= 2) return slow.future;
        return reduce;
      });
      await tester.pumpWidget(
        MaterialApp(
          theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.light),
          home: Scaffold(
            body: Column(
              children: [
                Expanded(
                  child: ReaderToolbarOverlay(
                    visible: true,
                    bookTitle: 'Test',
                    progressPercent: .5,
                    glossEnabled: true,
                    onBack: () {},
                    onOpenToc: () {},
                    onOpenTypography: () {},
                    onToggleGloss: () {},
                  ),
                ),
                FloatingCapsuleNavBar(currentIndex: 0, onTap: (_) {}),
              ],
            ),
          ),
        ),
      );
      await tester.pump();
      final apple = defaultTargetPlatform == TargetPlatform.iOS;
      expect(find.byType(BackdropFilter), findsNWidgets(3));
      expect(reads, apple ? 2 : 0);
      Future<void> resume() async {
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.inactive,
        );
        tester.binding.handleAppLifecycleStateChanged(
          AppLifecycleState.resumed,
        );
        await tester.pump();
        await tester.pump();
      }

      await resume();
      expect(
        find.byType(BackdropFilter),
        apple ? findsNothing : findsNWidgets(3),
      );
      slow.complete(false);
      await tester.pumpAndSettle();
      expect(
        find.byType(BackdropFilter),
        apple ? findsNothing : findsNWidgets(3),
      );
      reduce = false;
      await resume();
      expect(find.byType(BackdropFilter), findsNWidgets(3));
      expect(reads, apple ? 6 : 0);
      await tester.pumpWidget(const SizedBox.shrink());
      await resume();
      expect(reads, apple ? 6 : 0);
      expect(tester.takeException(), isNull);
    },
    variant: const TargetPlatformVariant({
      TargetPlatform.iOS,
      TargetPlatform.android,
    }),
  );
}
