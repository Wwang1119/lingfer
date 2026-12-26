import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/bootstrap.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  const platforms = TargetPlatformVariant({
    TargetPlatform.iOS,
    TargetPlatform.android,
  });
  for (final size in [const Size(320, 570), const Size(735, 325)]) {
    testWidgets(
      'startup recovers from storage then preferences errors at double scale $size',
      (tester) async {
        tester.view.physicalSize = size;
        tester.view.devicePixelRatio = 1;
        tester.platformDispatcher.textScaleFactorTestValue = 2;
        addTearDown(tester.view.reset);
        addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
        SharedPreferences.setMockInitialValues({'example': 'restored'});
        var storage = 0, preferences = 0, apps = 0;
        final blocked = Completer<SharedPreferences>();
        await tester.pumpWidget(
          LingferBootstrap(
            prepareBooks: () async {
              if (++storage == 1) throw StateError('path should never appear');
            },
            readPreferences: () {
              if (++preferences == 1) {
                return Future.error(StateError('preferences unavailable'));
              }
              return blocked.future;
            },
            child: Consumer(
              builder: (context, ref, child) {
                apps++;
                return Directionality(
                  textDirection: TextDirection.ltr,
                  child: Text(
                    ref.watch(sharedPreferencesProvider)!.getString('example')!,
                  ),
                );
              },
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(apps, 0);
        expect(preferences, 0);
        expect(find.textContaining('path should'), findsNothing);
        expect(find.text(LaunchStrings.storage), findsOneWidget);
        final retry = find.byKey(const Key('launch_retry'));
        await tester.ensureVisible(retry);
        await tester.pumpAndSettle();
        await tester.tap(retry);
        await tester.pumpAndSettle();
        expect(find.text(LaunchStrings.preferences), findsOneWidget);
        expect(apps, 0);
        await tester.ensureVisible(retry);
        await tester.pumpAndSettle();
        await tester.tap(retry);
        await tester.tap(retry);
        await tester.pump();
        expect(apps, 0);
        expect(storage, 3);
        expect(preferences, 2);
        expect(find.text(LaunchStrings.opening), findsOneWidget);
        blocked.complete(await SharedPreferences.getInstance());
        await tester.pumpAndSettle();
        expect(apps, 1);
        expect(find.text('restored'), findsOneWidget);
        expect(tester.takeException(), isNull);
      },
      variant: platforms,
    );
  }

  testWidgets(
    'a timed out preparation cannot start the app after retry or read preferences twice',
    (tester) async {
      final old = Completer<void>();
      var opens = 0, reads = 0;
      SharedPreferences.setMockInitialValues({});
      await tester.pumpWidget(
        LingferBootstrap(
          timeout: const Duration(milliseconds: 160),
          prepareBooks: () => ++opens == 1 ? old.future : Future.value(),
          readPreferences: () {
            reads++;
            return SharedPreferences.getInstance();
          },
          child: const SizedBox(key: Key('ready')),
        ),
      );
      await tester.pump(const Duration(milliseconds: 180));
      await tester.pumpAndSettle();
      expect(find.text(LaunchStrings.storage), findsOneWidget);
      expect(reads, 0);
      await tester.tap(find.text(LingferStrings.retry));
      await tester.pumpAndSettle();
      expect(reads, 1);
      expect(find.byKey(const Key('ready')), findsOneWidget);
      old.complete();
      await tester.pumpAndSettle();
      expect(reads, 1);
      expect(tester.takeException(), isNull);
    },
  );
}
