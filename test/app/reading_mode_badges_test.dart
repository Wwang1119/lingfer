import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/features/library/ui/continue_reading_card.dart';
import 'package:lingfer/features/settings/data/reading_prefs.dart';

import 'shell_fixture.dart';

void main() {
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      '$platform honors the same explicit and fallback modes in both badge locations',
      (tester) async {
        try {
          await showShell(
            tester,
            platform: platform,
            size: const Size(380, 760),
            scale: 1,
            theme: LingferThemeKind.light,
          );
          final hero = find.byType(ContinueReadingCard);
          final container = ProviderScope.containerOf(tester.element(hero));
          final prefs = container.read(readingPrefsProvider.notifier);
          final dao = container.read(booksDaoProvider);
          final id = tester.widget<ContinueReadingCard>(hero).book.id;
          expect((await dao.getBookById(id))!.readingMode, isNull);
          void check({required bool badge, required bool shortcut}) {
            expect(
              tester.widget<ContinueReadingCard>(hero).dueReviewCount,
              shortcut ? 4 : 0,
            );
            expect(
              find.text(LingferStrings.dueReviewBadge(4)),
              shortcut ? findsOneWidget : findsNothing,
            );
            expect(
              find.bySemanticsLabel('生词，今天待复习 4 个词'),
              badge ? findsOneWidget : findsNothing,
            );
          }

          check(badge: true, shortcut: false);
          await prefs.setNewBookDefaultMode('parallel');
          await tester.pumpAndSettle();
          check(badge: false, shortcut: false);
          await prefs.setNewBookDefaultMode('study');
          await tester.pumpAndSettle();
          check(badge: true, shortcut: true);
          await dao.updateBookReadingMode(bookId: id, readingMode: 'parallel');
          await tester.pumpAndSettle();
          check(badge: false, shortcut: false);
          await prefs.setNewBookDefaultMode(null);
          await tester.pumpAndSettle();
          check(badge: false, shortcut: false);
          await prefs.setNewBookDefaultMode('parallel');
          await dao.updateBookReadingMode(bookId: id, readingMode: 'study');
          await tester.pumpAndSettle();
          check(badge: true, shortcut: true);
          expect((await dao.getBookById(id))!.readingMode, 'study');
          await tester.pumpWidget(const SizedBox.shrink());
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      },
    );
  }
}
