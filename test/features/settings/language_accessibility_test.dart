import 'dart:ui' show CheckedState, Tristate;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/features/lexicon/data/lexicon_repository.dart';
import 'package:lingfer/features/settings/data/reading_prefs.dart';
import 'package:lingfer/features/settings/ui/settings_interactive_sample.dart';
import 'package:lingfer/features/settings/ui/settings_language_sheet.dart';
import 'package:lingfer/features/settings/ui/settings_option_controls.dart';
import 'package:lingfer/shared/widgets/widgets.dart';
import 'package:shared_preferences/shared_preferences.dart';

void main() {
  for (final platform in [TargetPlatform.iOS, TargetPlatform.android]) {
    testWidgets(
      '$platform source control wraps, exposes a single current option, and cannot pop the host twice',
      (tester) async {
        SharedPreferences.setMockInitialValues({
          'lingfer.v2.reading_language': 'zh',
        });
        final prefs = await SharedPreferences.getInstance();
        await tester.binding.setSurfaceSize(const Size(290, 590));
        addTearDown(() => tester.binding.setSurfaceSize(null));
        await tester.pumpWidget(
          ProviderScope(
            overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
            child: MaterialApp(
              theme: LingferAppTheme.buildMaterialTheme(
                LingferThemeKind.light,
              ).copyWith(platform: platform),
              builder: (context, child) => MediaQuery(
                data: MediaQuery.of(context).copyWith(
                  textScaler: const TextScaler.linear(2.2),
                  disableAnimations: true,
                ),
                child: child!,
              ),
              home: Scaffold(
                body: Center(
                  child: SizedBox(
                    width: 178,
                    child: Consumer(
                      builder: (context, ref, _) {
                        final language = ref
                            .watch(readingPrefsProvider)
                            .readingLanguage;
                        return SettingsSourceLanguageRow(
                          palette: LingferAppTheme.paletteOf(context),
                          currentLanguage: language,
                          onSelectLanguage: ref
                              .read(readingPrefsProvider.notifier)
                              .setReadingLanguage,
                          onOpenFallbackPicker: () =>
                              LingferBottomSheetShell.show<void>(
                                context: context,
                                builder: (_) =>
                                    const SettingsLanguagePickerSheet(),
                              ),
                        );
                      },
                    ),
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
        expect(tester.takeException(), isNull);
        final trigger = find.byKey(const Key('settings_source_language_row'));
        expect(tester.getSize(trigger).height, greaterThanOrEqualTo(48));
        expect(find.bySemanticsLabel('原文语言，中文与古籍'), findsOneWidget);
        await tester.tap(trigger);
        await tester.pumpAndSettle();
        final current = find.byKey(const Key('settings_lang_option_zh'));
        await tester.ensureVisible(current);
        await tester.pumpAndSettle();
        final data = tester.getSemantics(current).getSemanticsData();
        expect(data.label, contains(LingferStrings.langChinese));
        expect(data.label, contains(LingferStrings.langChineseDesc));
        if (platform == TargetPlatform.android) {
          expect(data.flagsCollection.isChecked, CheckedState.isTrue);
        } else {
          expect(data.flagsCollection.isSelected, Tristate.isTrue);
        }
        final option = find.byKey(const Key('settings_lang_option_ja'));
        await Scrollable.ensureVisible(tester.element(option), alignment: .4);
        await tester.pumpAndSettle();
        await tester.tap(option);
        await tester.tap(option, warnIfMissed: false);
        await tester.pumpAndSettle();
        expect(find.byType(SettingsLanguagePickerSheet), findsNothing);
        expect(find.text(LingferStrings.langJapanese), findsOneWidget);
        expect(prefs.getString('lingfer.v2.reading_language'), 'ja');
        expect(tester.takeException(), isNull);
      },
    );
  }

  testWidgets(
    'non-English previews are local, scaled, and do not open the English database',
    (tester) async {
      var reads = 0;
      final current = ValueNotifier(
        const ReadingPrefs(readingLanguage: ReadingLanguage.chinese),
      );
      addTearDown(current.dispose);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            lexiconDataSourceProvider.overrideWith((_) async {
              reads++;
              return kSettingsSampleFallbackLexicon;
            }),
          ],
          child: MaterialApp(
            theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.dark),
            home: Scaffold(
              body: SingleChildScrollView(
                child: SizedBox(
                  width: 234,
                  child: ValueListenableBuilder(
                    valueListenable: current,
                    builder: (_, prefs, _) =>
                        SettingsInteractiveSample(prefs: prefs),
                  ),
                ),
              ),
            ),
          ),
        ),
      );
      for (final (language, sample) in [
        (ReadingLanguage.japanese, LingferLanguageStrings.japanese),
        (ReadingLanguage.european, LingferLanguageStrings.european),
        (ReadingLanguage.chinese, LingferLanguageStrings.chinese),
        (ReadingLanguage.other, LingferLanguageStrings.other),
      ]) {
        for (final size in [16.0, 22.0]) {
          current.value = ReadingPrefs(
            readingLanguage: language,
            readerFontSize: size,
          );
          await tester.pumpAndSettle();
          expect(
            tester.widget<Text>(find.text(sample.body)).style!.fontSize,
            size,
          );
          expect(
            tester.widget<Text>(find.text(sample.translation)).style!.fontSize,
            size - 1,
          );
          expect(
            find.text(LingferStrings.settingsFontPreviewExample),
            findsNothing,
          );
          expect(find.text(LingferStrings.settingsSampleTapHint), findsNothing);
          expect(tester.takeException(), isNull);
        }
      }
      expect(reads, 0);
      current.value = const ReadingPrefs();
      await tester.pumpAndSettle();
      expect(reads, 1);
      expect(find.text(LingferStrings.settingsSampleTapHint), findsOneWidget);
    },
  );

  testWidgets('wrapped choices stay keyboard reachable with 48-point targets', (
    tester,
  ) async {
    final changed = <int>[];
    await tester.pumpWidget(
      MaterialApp(
        theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.sepia),
        home: Scaffold(
          body: SizedBox(
            width: 154,
            child: SettingsAdaptiveOptionBar<int>(
              value: 1,
              options: const [(1, '1'), (2, '2'), (3, '3'), (4, '4')],
              onChanged: changed.add,
            ),
          ),
        ),
      ),
    );
    for (final key in [
      LogicalKeyboardKey.tab,
      LogicalKeyboardKey.enter,
      LogicalKeyboardKey.tab,
      LogicalKeyboardKey.space,
    ]) {
      await tester.sendKeyEvent(key);
      await tester.pump();
    }
    expect(changed, [2]);
    expect(
      tester.getSize(find.bySemanticsLabel('2')).width,
      greaterThanOrEqualTo(48),
    );
    expect(
      tester.getSize(find.bySemanticsLabel('2')).height,
      greaterThanOrEqualTo(48),
    );
  });
}
