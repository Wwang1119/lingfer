import 'package:drift/drift.dart' show Value;
import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/app.dart';
import 'package:lingfer/app/router.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/core/platform/app_version_info.dart';
import 'package:lingfer/features/importer/data/import_service.dart';
import 'package:lingfer/features/importer/data/incoming_file_service.dart';
import 'package:lingfer/features/importer/data/v1_migration_service.dart';
import 'package:lingfer/features/library/data/booklist_repository.dart';
import 'package:lingfer/features/library/ui/library_pickers.dart';
import 'package:lingfer/features/settings/data/reading_prefs.dart';
import 'package:lingfer/features/vocab/data/vocab_service.dart';
import 'package:lingfer/shared/widgets/widgets.dart';

class _DeniedCameraImagePicker implements LibraryImagePicker {
  @override
  Future<String?> captureFromCamera() async {
    throw PlatformException(
      code: 'camera_access_denied',
      message: 'Camera permission denied',
    );
  }

  @override
  Future<List<String>> pickMultipleFromPhotos() async => const <String>[];
}

void main() {
  test('formatAppVersionBadge formats release and candidate commit badges', () {
    expect(
      formatAppVersionBadge(
        version: '2.7.1',
        buildNumber: '44',
        gitSha: '85352a8f9102',
        showCommitSha: false,
      ),
      'v2.7.1 (44)',
    );
    expect(
      formatAppVersionBadge(
        version: 'v2.7.1',
        buildNumber: '44',
        gitSha: '85352a8f9102',
        showCommitSha: true,
      ),
      'v2.7.1 (44) · 85352a8',
    );
    expect(
      formatAppVersionBadge(
        version: '2.7.1',
        buildNumber: '44',
        gitSha: '',
        showCommitSha: true,
      ),
      'v2.7.1 (44)',
    );
  });

  testWidgets(
    'Settings reads live native version/build via lingfer/app_metadata on both iOS and Android',
    (tester) async {
      const channel = MethodChannel('lingfer/test_app_metadata');
      tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
        channel,
        (call) async {
          if (call.method == 'getVersionInfo') {
            return <String, dynamic>{
              'version': '2.7.1',
              'buildNumber': '44',
            };
          }
          return null;
        },
      );
      addTearDown(() {
        tester.binding.defaultBinaryMessenger
            .setMockMethodCallHandler(channel, null);
      });

      for (final platform in <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ]) {
        debugDefaultTargetPlatformOverride = platform;
        final db = AppDatabase.inMemory();
        try {
          await tester.pumpWidget(
            ProviderScope(
              key: ValueKey<TargetPlatform>(platform),
              overrides: [
                appDatabaseProvider.overrideWithValue(db),
                appMetadataClientProvider.overrideWithValue(
                  const AppMetadataClient(channel: channel),
                ),
                v1MigrationBannerProvider.overrideWith((_) async => 0),
                booklistCatalogProvider
                    .overrideWith((_) async => const <BooklistItem>[]),
              ],
              child: const LingferApp(),
            ),
          );
          await tester.pumpAndSettle();

          await tester.tap(find.text(LingferStrings.tabSettings));
          await tester.pumpAndSettle();

          await tester.scrollUntilVisible(
            find.byKey(const Key('settings_version_badge_label')),
            220,
            scrollable: find.byType(Scrollable).first,
          );
          await tester.pumpAndSettle();

          final badgeText = tester.widget<Text>(
            find.byKey(const Key('settings_version_badge_label')),
          );
          expect(badgeText.data, startsWith('v2.7.1 (44)'));
          await tester.pumpWidget(const SizedBox.shrink());
          await tester.pump();
        } finally {
          debugDefaultTargetPlatformOverride = null;
          await tester.runAsync(db.close);
        }
      }
    },
  );

  testWidgets(
    'Android phone <-> Fold inner transitions preserve navigation state, recover from denied camera, and render M3 dialogs',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final db = AppDatabase.inMemory();
      late IncomingFileService incomingSvc;
      try {
        incomingSvc = IncomingFileService(
          importService: ImportService(booksDao: db.booksDao),
        );

        // Start on Android phone / Fold outer width (390x844)
        tester.view.physicalSize = const Size(390, 844);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              incomingFileServiceProvider.overrideWithValue(incomingSvc),
              libraryImagePickerProvider.overrideWithValue(
                _DeniedCameraImagePicker(),
              ),
              v1MigrationBannerProvider.overrideWith((_) async => 0),
              booklistCatalogProvider
                  .overrideWith((_) async => const <BooklistItem>[]),
            ],
            child: const LingferApp(),
          ),
        );
        await tester.pumpAndSettle();

        // Android phone uses M3 bottom navigation bar, not side rail
        expect(find.byType(AndroidM3BottomNavBar), findsOneWidget);
        expect(find.byType(AndroidM3NavRail), findsNothing);

        // Open '+' menu on Android phone -> Material bottom sheet with 4 actions
        await tester.tap(find.byIcon(CupertinoIcons.add));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('p1_material_bottom_add_menu')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('p1_action_import_file')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('p1_action_camera_ocr')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('p1_action_pick_photos')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('p1_action_curated_books')),
          findsOneWidget,
        );

        // Deny camera permission -> returns cleanly to Bookshelf with Chinese banner
        await tester.tap(find.byKey(const Key('p1_action_camera_ocr')));
        await tester.pumpAndSettle();
        expect(find.text('请在系统设置中允许语渡访问相机后再试。'), findsOneWidget);

        // Rejecting an incoming .docx renders Material 3 AlertDialog on Android
        await incomingSvc.handleRawEvent(<String, dynamic>{
          'error': 'unsupported_format',
          'displayName': 'legacy_notes.docx',
        });
        await tester.pumpAndSettle();
        expect(find.byType(AlertDialog), findsOneWidget);
        expect(find.byType(CupertinoAlertDialog), findsNothing);
        expect(
          find.text(LingferStrings.unsupportedIncomingMessage),
          findsOneWidget,
        );
        await tester.tap(find.text(LingferStrings.confirm));
        await tester.pumpAndSettle();

        // Switch to Vocab tab, then unfold to Fold inner wide screen (768x841)
        await tester.tap(find.text(LingferStrings.tabVocab));
        await tester.pumpAndSettle();
        expect(find.text(LingferStrings.noVocabTitle), findsOneWidget);

        tester.view.physicalSize = const Size(768, 841);
        await tester.pumpAndSettle();

        // Active tab stays on Vocab and navigation morphs to AndroidM3NavRail
        expect(find.byType(AndroidM3NavRail), findsOneWidget);
        expect(find.byType(AndroidM3BottomNavBar), findsNothing);
        expect(find.text(LingferStrings.noVocabTitle), findsOneWidget);

        // Switch back to Bookshelf via left rail and verify wide anchored '+' popover
        await tester.tap(find.text(LingferStrings.tabLibrary));
        await tester.pumpAndSettle();
        await tester.tap(find.text(LingferStrings.addContent));
        await tester.pumpAndSettle();
        expect(
          find.byKey(const Key('p1_anchored_add_menu')),
          findsOneWidget,
        );
        Navigator.of(
          tester.element(find.byKey(const Key('p1_anchored_add_menu'))),
        ).pop();
        await tester.pumpAndSettle();
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
      } finally {
        debugDefaultTargetPlatformOverride = null;
        incomingSvc.dispose();
        await tester.runAsync(db.close);
      }
    },
  );

  testWidgets(
    'Android Fold outer/inner & rotation preserve reading position and dual-context review jumps back to exact sentences',
    (tester) async {
      debugDefaultTargetPlatformOverride = TargetPlatform.android;
      final db = AppDatabase.inMemory();
      try {
        tester.view.physicalSize = const Size(344, 882);
        tester.view.devicePixelRatio = 1.0;
        addTearDown(() {
          tester.view.resetPhysicalSize();
          tester.view.resetDevicePixelRatio();
        });

        final container = ProviderContainer(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            v1MigrationBannerProvider.overrideWith((_) async => 0),
            booklistCatalogProvider
                .overrideWith((_) async => const <BooklistItem>[]),
          ],
        );

        await tester.runAsync(() async {
          final now = DateTime.utc(2026, 12, 24, 6);
          await db.booksDao.insertBookWithContent(
            book: BooksCompanion.insert(
              id: 'p4-book',
              title: 'River and Finance Notes',
              author: 'Synthetic Test',
              sourceType: 'txt',
              filePath: 'p4-book.txt',
              addedAt: now,
              progressParagraphId: const Value('p4-p18'),
              progressPercent: const Value(0.75),
            ),
            chapterEntries: <ChaptersCompanion>[
              ChaptersCompanion.insert(
                id: 'p4-c0',
                bookId: 'p4-book',
                index: 0,
                title: 'Chapter 1',
              ),
            ],
            paragraphEntries: List<ParagraphsCompanion>.generate(24, (i) {
              final text = switch (i) {
                0 => 'They sat on the river bank watching the quiet water.',
                18 =>
                  'She applied for a bank loan to expand the small bookshop.',
                _ =>
                  'Filler paragraph number $i keeps the chapter tall enough across screen sizes.',
              };
              return ParagraphsCompanion.insert(
                id: 'p4-p$i',
                bookId: 'p4-book',
                chapterId: 'p4-c0',
                index: i,
                content: text,
              );
            }),
          );

          final vocabSvc = container.read(vocabServiceProvider);
          await vocabSvc.saveWordToVocab(
            lemma: 'bank',
            surface: 'bank',
            sentence: 'They sat on the river bank watching the quiet water.',
            bookId: 'p4-book',
            paragraphId: 'p4-p0',
            dictSense: 'n. 岸；银行',
            contextSense: 'n. 河岸',
            now: now.subtract(const Duration(minutes: 5)),
          );
          await vocabSvc.saveWordToVocab(
            lemma: 'bank',
            surface: 'bank',
            sentence:
                'She applied for a bank loan to expand the small bookshop.',
            bookId: 'p4-book',
            paragraphId: 'p4-p18',
            dictSense: 'n. 岸；银行',
            contextSense: 'n. 银行',
            allowAdditionalContext: true,
            now: now,
          );
        });

        await tester.pumpWidget(
          UncontrolledProviderScope(
            container: container,
            child: const LingferApp(),
          ),
        );
        await tester.pumpAndSettle();

        final router = container.read(routerProvider);
        router.push(LingferRoutes.readerPath('p4-book'));
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pumpAndSettle();

        bool isLoanParagraphVisible() {
          return find
              .byWidgetPredicate(
                (w) =>
                    w is RichText &&
                    w.text.toPlainText().contains('bank loan'),
              )
              .evaluate()
              .isNotEmpty;
        }

        expect(isLoanParagraphVisible(), isTrue);

        // Adjust theme + reading font size while reading, then unfold to Fold inner & rotate
        await container
            .read(themeKindProvider.notifier)
            .setTheme(LingferThemeKind.sepia);
        await container
            .read(readingPrefsProvider.notifier)
            .setReaderFontSize(22);
        await tester.pumpAndSettle();
        expect(isLoanParagraphVisible(), isTrue);

        tester.view.physicalSize = const Size(674, 841); // Fold inner portrait
        await tester.pumpAndSettle();
        expect(isLoanParagraphVisible(), isTrue);

        tester.view.physicalSize = const Size(841, 674); // Landscape rotation
        await tester.pumpAndSettle();
        expect(isLoanParagraphVisible(), isTrue);

        // Jump via Review source link to context 1 (river bank at p4-p0)
        router.go(
          LingferRoutes.readerPath(
            'p4-book',
            paragraphId: 'p4-p0',
            highlightWord: 'bank',
          ),
        );
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pumpAndSettle();
        expect(
          find.byWidgetPredicate(
            (w) =>
                w is RichText && w.text.toPlainText().contains('river bank'),
          ),
          findsOneWidget,
        );

        // Switch to Galaxy Z Fold5 real outer cover width (904/420*160 ≈ 309dp)
        // and verify Vocab tab `今天待复习 1 个` never stacks vertically!
        tester.view.physicalSize = const Size(309, 792);
        router.go(LingferRoutes.vocab);
        await tester.runAsync(
          () => Future<void>.delayed(const Duration(milliseconds: 60)),
        );
        await tester.pumpAndSettle();

        final dueHeaderFinder =
            find.byKey(const Key('vocab_due_review_header_title'));
        expect(dueHeaderFinder, findsOneWidget);
        final dueHeaderSize = tester.getSize(dueHeaderFinder);
        // Single horizontal line must be wide and compact (< 32dp tall), never vertical
        expect(dueHeaderSize.width, greaterThan(95.0));
        expect(dueHeaderSize.height, lessThan(32.0));
        expect(
          find.byKey(const Key('vocab_review_by_source_button')),
          findsOneWidget,
        );
        expect(
          find.byKey(const Key('vocab_start_review_button')),
          findsOneWidget,
        );
        expect(tester.takeException(), isNull);

        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pump();
        container.dispose();
      } finally {
        debugDefaultTargetPlatformOverride = null;
        await tester.runAsync(db.close);
      }
    },
  );
}
