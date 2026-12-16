import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/features/auth/data/auth_api_client.dart';
import 'package:lingfer/features/auth/data/auth_session_store.dart';
import 'package:lingfer/features/auth/domain/auth_models.dart';
import 'package:lingfer/features/auth/ui/email_auth_sheet.dart';
import 'package:lingfer/features/lexicon/domain/lexicon_models.dart';
import 'package:lingfer/features/reader/domain/reading_mode.dart';
import 'package:lingfer/features/reader/ui/glossed_paragraph_text.dart';
import 'package:lingfer/features/reader/ui/word_lookup_sheet.dart';
import 'package:lingfer/features/settings/data/reading_prefs.dart';
import 'package:lingfer/features/settings/ui/settings_screen.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  testWidgets(
    'R3 Account: hides entry when service is unconfigured, shows compact row + consequence sheet when configured, and renders signed-in state',
    (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      // 1) Unconfigured account service -> entry completely hidden
      final unconfiguredApi = AuthApiClient(
        httpClient: MockClient((_) async => http.Response('{}', 200)),
        baseUrl: '',
      );
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            sharedPreferencesProvider.overrideWithValue(prefs),
            authSessionStoreProvider.overrideWithValue(
              InMemoryAuthSessionStore(),
            ),
            authApiClientProvider.overrideWithValue(unconfiguredApi),
          ],
          child: MaterialApp(
            theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.light),
            home: const SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(LingferStrings.emailLoginEntryTitle), findsNothing);
      expect(
        find.byKey(const Key('settings_account_entry_row')),
        findsNothing,
      );

      // 2) Configured & signed out -> whole row `邮箱登录 ›` + `不登录也能阅读和复习`, no redundant `登录` pill
      final configuredApi = AuthApiClient(
        httpClient: MockClient(
          (_) async => http.Response(
            jsonEncode(<String, dynamic>{
              'user': <String, dynamic>{
                'id': 'u_1',
                'masked_email': 'r***r@mail.example',
                'status': 'active',
                'plan_tier': 'free',
                'created_at': 1765843200,
              },
            }),
            200,
          ),
        ),
        baseUrl: 'https://auth.lingfer.example',
      );
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey<String>('configured_signed_out'),
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            sharedPreferencesProvider.overrideWithValue(prefs),
            authSessionStoreProvider.overrideWithValue(
              InMemoryAuthSessionStore(),
            ),
            authApiClientProvider.overrideWithValue(configuredApi),
          ],
          child: MaterialApp(
            theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.light),
            home: const SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text(LingferStrings.emailLoginEntryTitle), findsOneWidget);
      expect(find.text(LingferStrings.emailLoginEntrySubtitle), findsOneWidget);
      expect(find.byKey(const Key('settings_account_chevron')), findsOneWidget);
      expect(find.text(LingferStrings.emailLoginAction), findsNothing);

      // Open login sheet -> states `首次验证后自动创建账号` and `书籍和学习记录仍在本机`
      await tester.tap(find.byKey(const Key('settings_account_entry_row')));
      await tester.pumpAndSettle();
      expect(
        find.textContaining('首次验证后自动创建账号'),
        findsOneWidget,
      );
      expect(
        find.textContaining('书籍和学习记录仍在本机'),
        findsOneWidget,
      );
      Navigator.of(tester.element(find.byType(EmailAuthSheet))).pop();
      await tester.pumpAndSettle();

      // 3) Configured & signed in -> shows masked email + active badge
      final nowSec = DateTime.now().toUtc().millisecondsSinceEpoch ~/ 1000;
      final signedInStore = InMemoryAuthSessionStore();
      await signedInStore.writeSnapshot(
        StoredAuthSnapshot(
          user: AuthUser(
            id: 'u_1',
            maskedEmail: 'r***r@mail.example',
            status: 'active',
            planTier: 'free',
            createdAtEpochSeconds: nowSec,
          ),
          session: AuthSession(
            sessionId: 'sess_1',
            accessToken: 'tok_access',
            refreshToken: 'tok_refresh',
            accessExpiresAtEpochSeconds: nowSec + 3600,
            refreshExpiresAtEpochSeconds: nowSec + 86400,
          ),
        ),
      );
      await tester.pumpWidget(
        ProviderScope(
          key: const ValueKey<String>('configured_signed_in'),
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            sharedPreferencesProvider.overrideWithValue(prefs),
            authSessionStoreProvider.overrideWithValue(signedInStore),
            authApiClientProvider.overrideWithValue(configuredApi),
          ],
          child: MaterialApp(
            theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.light),
            home: const SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('r***r@mail.example'), findsOneWidget);
      expect(find.text(LingferStrings.accountStatusActive), findsOneWidget);
    },
  );

  testWidgets(
    'R3 Source Language: renders iOS checklist vs Android radio list, collapses English-only rows for non-English, and preserves saved English preferences + eu value',
    (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      for (final platform in <TargetPlatform>[
        TargetPlatform.iOS,
        TargetPlatform.android,
      ]) {
        debugDefaultTargetPlatformOverride = platform;
        try {
          await prefs.clear();
          await tester.pumpWidget(
            ProviderScope(
              key: ValueKey<TargetPlatform>(platform),
              overrides: [
                appDatabaseProvider.overrideWithValue(db),
                sharedPreferencesProvider.overrideWithValue(prefs),
              ],
              child: MaterialApp(
                theme: LingferAppTheme.buildMaterialTheme(
                  LingferThemeKind.light,
                ),
                home: const SettingsScreen(),
              ),
            ),
          );
          await tester.pumpAndSettle();

          // Set custom English preferences: 考研 (5), 多 (high), 对照 (parallel)
          await tester.ensureVisible(find.text(LingferStrings.levelKy));
          await tester.pumpAndSettle();
          await tester.tap(find.text(LingferStrings.levelKy));
          await tester.pumpAndSettle();
          await tester.ensureVisible(
            find.text(LingferStrings.settingsDensityHigh),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.text(LingferStrings.settingsDensityHigh));
          await tester.pumpAndSettle();
          await tester.ensureVisible(find.text(LingferStrings.modeParallel));
          await tester.pumpAndSettle();
          await tester.tap(find.text(LingferStrings.modeParallel));
          await tester.pumpAndSettle();

          expect(prefs.getInt('lingfer.v2.user_level'), 5);
          expect(prefs.getString('lingfer.v2.gloss_density'), 'high');
          expect(
            prefs.getString('lingfer.v2.new_book_mode'),
            'parallel',
          );

          // Open language picker -> iOS checklist vs Android single-choice radio list
          await tester.ensureVisible(
            find.byKey(const Key('settings_source_language_row')),
          );
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const Key('settings_source_language_row')));
          await tester.pumpAndSettle();

          if (platform == TargetPlatform.iOS) {
            expect(
              find.byKey(const Key('settings_language_ios_checklist')),
              findsOneWidget,
            );
            expect(
              find.byKey(const Key('settings_lang_check_en')),
              findsOneWidget,
            );
          } else {
            expect(
              find.byKey(const Key('settings_language_android_radiolist')),
              findsOneWidget,
            );
            expect(
              find.byKey(const Key('settings_lang_radio_en_on')),
              findsOneWidget,
            );
            expect(
              find.byKey(const Key('settings_lang_radio_ja_off')),
              findsOneWidget,
            );
          }

          // Switch to 法 / 德 / 西 (`eu`) -> collapses English-only rows while preserving English prefs!
          await tester.tap(find.byKey(const ValueKey<String>('settings_lang_option_eu')));
          await tester.pumpAndSettle();

          expect(prefs.getString('lingfer.v2.reading_language'), 'eu');
          expect(find.text(LingferStrings.langEuropean), findsOneWidget);
          expect(find.text(LingferStrings.myLevelSetting), findsNothing);
          expect(find.text(LingferStrings.glossDensitySetting), findsNothing);
          expect(
            find.text(LingferStrings.newBookDefaultModeLabel),
            findsNothing,
          );
          expect(find.text(LingferStrings.nonEnglishSettingHint), findsOneWidget);

          // Underlying English preferences remain untouched in storage!
          expect(prefs.getInt('lingfer.v2.user_level'), 5);
          expect(prefs.getString('lingfer.v2.gloss_density'), 'high');
          expect(
            prefs.getString('lingfer.v2.new_book_mode'),
            'parallel',
          );

          // Also verify 中文与古籍 hint
          await tester.tap(find.byKey(const Key('settings_source_language_row')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey<String>('settings_lang_option_zh')));
          await tester.pumpAndSettle();
          expect(find.text(LingferStrings.chineseSettingHint), findsOneWidget);

          // Switch back to 英语 -> previously chosen English preferences are restored intact!
          await tester.tap(find.byKey(const Key('settings_source_language_row')));
          await tester.pumpAndSettle();
          await tester.tap(find.byKey(const ValueKey<String>('settings_lang_option_en')));
          await tester.pumpAndSettle();

          final container = ProviderScope.containerOf(
            tester.element(find.byType(SettingsScreen)),
          );
          final restored = container.read(readingPrefsProvider);
          expect(restored.userLevel, 5);
          expect(restored.glossDensity, GlossDensity.high);
          expect(restored.newBookDefaultMode, 'parallel');
          await tester.scrollUntilVisible(
            find.byKey(const Key('settings_sample_parallel_translation')),
            120,
            scrollable: find.byType(Scrollable).first,
          );
          expect(
            find.byKey(const Key('settings_sample_parallel_translation')),
            findsOneWidget,
          );
        } finally {
          debugDefaultTargetPlatformOverride = null;
        }
      }
    },
  );

  testWidgets(
    'R3 Shared Interactive Sample & Per-Book Mode Isolation: responds live to level, density, mode, and font size with zero network/DB writes, and never overrides explicit book modes',
    (tester) async {
      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase.inMemory();
      addTearDown(db.close);

      var aiNetworkCalls = 0;
      final spyAi = AiClient(
        vocabDao: db.vocabDao,
        httpClient: MockClient((_) async {
          aiNetworkCalls += 1;
          return http.Response('{}', 500);
        }),
        proxyUrl: 'https://proxy.example.com',
        appSecret: 'secret',
      );

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            sharedPreferencesProvider.overrideWithValue(prefs),
            aiClientProvider.overrideWithValue(spyAi),
          ],
          child: MaterialApp(
            theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.light),
            home: const SettingsScreen(),
          ),
        ),
      );
      await tester.pumpAndSettle();

      GlossedParagraphText sampleWidget() => tester.widget<GlossedParagraphText>(
            find.byKey(const Key('settings_interactive_sample_paragraph')),
          );

      // 1) Keep threshold hint `优先标注高于此等级的词` visible; test density `少 -> 适中 -> 多`
      expect(find.text('优先标注高于此等级的词'), findsOneWidget);
      await tester.tap(find.text(LingferStrings.settingsDensityLow));
      await tester.pumpAndSettle();
      final lowCount = sampleWidget().glosses.length;

      await tester.tap(find.text(LingferStrings.settingsDensityMedium));
      await tester.pumpAndSettle();
      final medCount = sampleWidget().glosses.length;

      await tester.tap(find.text(LingferStrings.settingsDensityHigh));
      await tester.pumpAndSettle();
      final highCount = sampleWidget().glosses.length;

      expect(lowCount, lessThan(medCount));
      expect(medCount, lessThan(highCount));

      // 2) Under `多` (31-word sample, max 4 regular glosses), stepping `四级 -> 六级 -> 考研 -> 托福` decreases gloss count monotonically `4 -> 3 -> 2 -> 1`
      final levelCounts = <int>[];
      for (final label in <String>[
        LingferStrings.levelCet4,
        LingferStrings.levelCet6,
        LingferStrings.levelKy,
        LingferStrings.levelToefl,
      ]) {
        await tester.ensureVisible(find.text(label));
        await tester.pumpAndSettle();
        await tester.tap(find.text(label));
        await tester.pumpAndSettle();
        levelCounts.add(sampleWidget().glosses.length);
      }
      expect(levelCounts, <int>[4, 3, 2, 1]);

      // 3) Mode consequence & sample visualization + per-book explicit mode isolation
      expect(
        find.text('精选原著用学习模式，导入文件用阅读模式'),
        findsOneWidget,
      );
      expect(sampleWidget().glossEnabled, isTrue);

      await tester.ensureVisible(find.text(LingferStrings.modeReading));
      await tester.pumpAndSettle();
      await tester.tap(find.text(LingferStrings.modeReading));
      await tester.pumpAndSettle();
      expect(
        find.text('精选原著用学习模式，导入文件用阅读模式'),
        findsNothing,
      );
      expect(sampleWidget().glossEnabled, isFalse);
      expect(sampleWidget().showWordMarks, isTrue);

      await tester.ensureVisible(find.text(LingferStrings.modeParallel));
      await tester.pumpAndSettle();
      await tester.tap(find.text(LingferStrings.modeParallel));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byKey(const Key('settings_sample_parallel_translation')),
        120,
        scrollable: find.byType(Scrollable).first,
      );
      expect(
        find.byKey(const Key('settings_sample_parallel_translation')),
        findsOneWidget,
      );

      // Verify per-book explicit mode is NEVER overwritten by global default changes
      final explicitStudyPdf = Book(
        id: 'book_explicit_study',
        title: 'Paper with Explicit Study Mode',
        author: 'Author',
        sourceType: 'pdf',
        filePath: 'books/p.pdf',
        readingMode: 'study',
        addedAt: DateTime(2026, 12, 16),
        progressPercent: 0,
      );
      final unsetImportedPdf = Book(
        id: 'book_unset_mode',
        title: 'Imported Paper without Explicit Mode',
        author: 'Author',
        sourceType: 'pdf',
        filePath: 'books/u.pdf',
        readingMode: null,
        addedAt: DateTime(2026, 12, 16),
        progressPercent: 0,
      );
      final container = ProviderScope.containerOf(
        tester.element(find.byType(SettingsScreen)),
      );
      final currentDefault =
          container.read(readingPrefsProvider).newBookDefaultMode;
      expect(currentDefault, 'parallel');
      expect(
        ReadingMode.resolveForBook(
          explicitStudyPdf,
          newBookDefaultOverride: ReadingMode.tryParse(currentDefault),
        ),
        ReadingMode.study,
      );
      expect(
        ReadingMode.resolveForBook(
          unsetImportedPdf,
          newBookDefaultOverride: ReadingMode.tryParse(currentDefault),
        ),
        ReadingMode.parallel,
      );

      // 4) Tap `ubiquitous` inside the shared interactive sample -> opens offline lookup card, scales font live, 0 network & 0 DB writes!
      await tester.scrollUntilVisible(
        find.text(LingferStrings.modeStudy),
        -120,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.ensureVisible(find.text(LingferStrings.modeStudy));
      await tester.pumpAndSettle();
      await tester.tap(find.text(LingferStrings.modeStudy));
      await tester.pumpAndSettle();
      await tester.ensureVisible(
        find.byKey(const Key('settings_interactive_sample_paragraph')),
      );
      await tester.pumpAndSettle();

      final paraFinder = find.descendant(
        of: find.byKey(const Key('settings_interactive_sample_paragraph')),
        matching: find.text(LingferStrings.settingsSharedSampleBody),
      );
      final renderPara = tester.renderObject<RenderParagraph>(paraFinder);
      final wordStart =
          LingferStrings.settingsSharedSampleBody.indexOf('ubiquitous');
      final wordBox = renderPara
          .getBoxesForSelection(
            TextSelection(
              baseOffset: wordStart,
              extentOffset: wordStart + 'ubiquitous'.length,
            ),
          )
          .first
          .toRect();
      await tester.tapAt(renderPara.localToGlobal(wordBox.center));
      await tester.pumpAndSettle();

      expect(find.byType(WordLookupSheet), findsOneWidget);
      await tester.tap(find.byKey(const Key('word_lookup_font_increase')));
      await tester.pumpAndSettle();
      expect(sampleWidget().fontSize, 20.0);

      await tester.ensureVisible(find.text(LingferStrings.addToVocab));
      await tester.pumpAndSettle();
      await tester.tap(find.text(LingferStrings.addToVocab));
      await tester.pumpAndSettle();
      await tester.ensureVisible(find.text(LingferStrings.markAsKnown));
      await tester.pumpAndSettle();
      await tester.tap(find.text(LingferStrings.markAsKnown));
      await tester.pumpAndSettle();

      expect(aiNetworkCalls, 0);
      final vocabRows = await tester.runAsync(
        () => db.select(db.vocabEntries).get(),
      );
      final knownRows = await tester.runAsync(
        () => db.select(db.knownWords).get(),
      );
      expect(vocabRows, isEmpty);
      expect(knownRows, isEmpty);
    },
  );

  testWidgets(
    'R3 Narrow 320px + Large TextScaler 1.4x + Keyboard + Privacy Detail: wraps options without clipping, keeps login sheet unobstructed, and accurately discloses auto prefetch & parallel translation',
    (tester) async {
      tester.view.physicalSize = const Size(320 * 2, 660 * 2);
      tester.view.devicePixelRatio = 2.0;
      addTearDown(() {
        tester.view.resetPhysicalSize();
        tester.view.resetDevicePixelRatio();
      });

      SharedPreferences.setMockInitialValues(<String, Object>{});
      final prefs = await SharedPreferences.getInstance();
      final db = AppDatabase.inMemory();
      addTearDown(db.close);
      final authApi = AuthApiClient(
        httpClient: MockClient((_) async => http.Response('{}', 200)),
        baseUrl: 'https://auth.lingfer.example',
      );

      double keyboardBottomInset = 0.0;
      late StateSetter updateKeyboard;

      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            sharedPreferencesProvider.overrideWithValue(prefs),
            authSessionStoreProvider.overrideWithValue(
              InMemoryAuthSessionStore(),
            ),
            authApiClientProvider.overrideWithValue(authApi),
          ],
          child: StatefulBuilder(
            builder: (context, setHostState) {
              updateKeyboard = setHostState;
              return Consumer(
                builder: (context, ref, _) {
                  final kind = ref.watch(themeKindProvider);
                  return MaterialApp(
                    theme: LingferAppTheme.buildMaterialTheme(kind),
                    builder: (ctx, child) {
                      final mq = MediaQuery.of(ctx);
                      return MediaQuery(
                        data: mq.copyWith(
                          textScaler: const TextScaler.linear(1.4),
                          viewInsets: EdgeInsets.only(
                            bottom: keyboardBottomInset,
                          ),
                        ),
                        child: child ?? const SizedBox.shrink(),
                      );
                    },
                    home: const SettingsScreen(),
                  );
                },
              );
            },
          ),
        ),
      );
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      // 5-option `词汇等级` adapts into wrapped multi-line chips (`大字时分行`) rather than squeezing into 1 narrow segmented row
      expect(
        find.descendant(
          of: find.byKey(const Key('settings_level_option_bar')),
          matching: find.byType(Wrap),
        ),
        findsOneWidget,
      );

      // Open EmailAuthSheet under 320px + 1.4x TextScaler + 280px open keyboard -> scrollable & unobstructed
      await tester.tap(find.byKey(const Key('settings_account_entry_row')));
      await tester.pumpAndSettle();
      updateKeyboard(() => keyboardBottomInset = 280.0);
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.enterText(
        find.byKey(kEmailAuthAddressInputKey),
        'narrow_large_text@mail.example',
      );
      await tester.pump();
      await tester.ensureVisible(find.text(LingferStrings.sendSixDigitCode));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      updateKeyboard(() => keyboardBottomInset = 0.0);
      Navigator.of(tester.element(find.byType(EmailAuthSheet))).pop();
      await tester.pumpAndSettle();

      // Verify near-action network note & inspectable privacy sheet accurately cover auto prefetch + parallel translation
      expect(
        LingferStrings.readingNetworkInlineNote.contains('仅在你点词'),
        isFalse,
      );
      expect(
        LingferStrings.readingNetworkInlineNote.contains('停留预取'),
        isTrue,
      );
      expect(
        LingferStrings.readingNetworkInlineNote.contains('对照'),
        isTrue,
      );
      expect(LingferStrings.privacySummary.contains('仅在你点词'), isFalse);

      // Switch across Sepia & Dark themes at 320px + 1.4x scale and open Privacy Detail sheet
      await tester.scrollUntilVisible(
        find.text(LingferStrings.themeSepia),
        140,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.text(LingferStrings.themeSepia));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.tap(find.text(LingferStrings.themeDark));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      await tester.scrollUntilVisible(
        find.byKey(const Key('settings_privacy_about_row')),
        160,
        scrollable: find.byType(Scrollable).first,
      );
      await tester.pumpAndSettle();
      await tester.tap(find.byKey(const Key('settings_privacy_about_row')));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);

      expect(
        find.text(LingferStrings.privacyDetailSheetTitle),
        findsOneWidget,
      );
      expect(
        find.text(LingferStrings.privacyScopeAutoAiTitle),
        findsOneWidget,
      );
      expect(
        find.text(LingferStrings.privacyScopeDeleteTitle),
        findsOneWidget,
      );
    },
  );
}
