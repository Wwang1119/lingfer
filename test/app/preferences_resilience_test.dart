import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/app.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/storage/app_preferences.dart';
import 'package:lingfer/features/settings/data/reading_prefs.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'shell_fixture.dart';

class _Prefs extends Fake implements SharedPreferences {
  final values = <String, Object>{'lingfer.v2.onboarding_done': true};
  final writes = <Object?>[];
  bool throws = false, deny = false;
  Completer<void>? pause;
  @override
  bool containsKey(String key) => values.containsKey(key);
  @override
  Object? get(String key) => values[key];
  @override
  Set<String> getKeys() => values.keys.toSet();
  @override
  String? getString(String key) => values[key] as String?;
  @override
  bool? getBool(String key) => values[key] as bool?;
  Future<bool> _write(String key, Object? value) async {
    writes.add(value);
    final delay = pause;
    pause = null;
    if (delay != null) await delay.future;
    if (throws) throw StateError('unavailable');
    if (deny) return false;
    if (value == null) {
      values.remove(key);
    } else {
      values[key] = value;
    }
    return true;
  }

  @override
  Future<bool> setBool(String key, bool value) => _write(key, value);
  @override
  Future<bool> setString(String key, String value) => _write(key, value);
  @override
  Future<bool> setDouble(String key, double value) => _write(key, value);
  @override
  Future<bool> setInt(String key, int value) => _write(key, value);
  @override
  Future<bool> remove(String key) => _write(key, null);
}

void main() {
  ProviderContainer scope(SharedPreferences prefs) {
    final ref = ProviderContainer(
      overrides: [sharedPreferencesProvider.overrideWithValue(prefs)],
    );
    addTearDown(ref.dispose);
    return ref;
  }

  test(
    'bad keys fall back independently, compatible sizes and inherited levels survive the upgrade',
    () async {
      final prefs = _Prefs();
      prefs.values.addAll({
        'lingfer.v2.theme_kind': 12,
        'lingfer.v2.reader_font_size': 22,
        'lingfer.v2.adaptive_gloss_enabled': 'false',
        'lingfer.v2.gloss_enabled': 0,
        'lingfer.v2.user_level': 'four',
        'lingfer.v2.new_book_mode': 'retired',
        'lingfer.v2.reader_margin': -444,
        'lingfer.v2.reading_language': 'ja',
        'lingfer.v2.reader_line_spacing': 'large',
        'companion_level_v1': 'ielts',
      });
      final ref = scope(prefs);
      final reading = ref.read(readingPrefsProvider);
      expect(reading.userLevel, 6);
      expect(reading.glossEnabled, isTrue);
      expect(reading.adaptiveGlossEnabled, isFalse);
      expect(reading.newBookDefaultMode, isNull);
      expect(reading.readingLanguage, ReadingLanguage.japanese);
      expect(reading.readerFontSize, 22);
      expect(reading.marginStep, -1);
      expect(reading.spacingStep, 0);
      expect(ref.read(themeKindProvider), LingferThemeKind.light);
      expect(prefs.writes, isEmpty);
    },
  );

  test(
    'write errors keep the live appearance, and retry never restores an older selection',
    () async {
      final prefs = _Prefs()..deny = true;
      final ref = scope(prefs);
      final controller = ref.read(readingPrefsProvider.notifier);
      final theme = ref.read(themeKindProvider.notifier);
      final writer = ref.read(settingWritesProvider.notifier);
      await controller.setReaderFontSize(16);
      await theme.setTheme(LingferThemeKind.sepia);
      prefs.deny = false;
      prefs.throws = true;
      await controller.setPageLayout(spacing: 1, margin: -1);
      expect(ref.read(themeKindProvider), LingferThemeKind.sepia);
      expect(ref.read(readingPrefsProvider).readerFontSize, 16);
      expect(ref.read(settingWritesProvider), 4);
      prefs.throws = false;
      final gate = prefs.pause = Completer<void>();
      final first = controller.setReaderFontSize(20);
      await Future<void>.delayed(Duration.zero);
      final second = controller.setReaderFontSize(22);
      final retry = writer.retry();
      final retry2 = writer.retry();
      expect(ref.read(readingPrefsProvider).readerFontSize, 22);
      gate.complete();
      await Future.wait([first, second, retry, retry2]);
      expect(ref.read(settingWritesProvider), 0);
      final stored = scope(prefs);
      expect(stored.read(readingPrefsProvider).readerFontSize, 22);
      expect(stored.read(themeKindProvider), LingferThemeKind.sepia);
      expect(stored.read(readingPrefsProvider).spacingStep, 1);
      expect(stored.read(readingPrefsProvider).marginStep, -1);
      expect(prefs.writes.where((v) => v == 16), hasLength(1));
      expect(prefs.writes.where((v) => v == 'sepia'), hasLength(2));
    },
  );

  for (final device in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      '$device a background write never closes another notification, and settings retains a working retry at 200%',
      (tester) async {
        final prefs = _Prefs();
        try {
          await showShell(
            tester,
            platform: device,
            size: const Size(320, 650),
            scale: 2,
            theme: LingferThemeKind.sepia,
            preferences: prefs,
            empty: true,
          );
          final context = tester.element(find.byType(LingferApp));
          final ref = ProviderScope.containerOf(context, listen: false);
          final controller = ref.read(readingPrefsProvider.notifier);
          final messenger = ScaffoldMessenger.of(
            tester.element(find.byType(Scaffold).first),
          );
          messenger.showSnackBar(const SnackBar(content: Text('Existing')));
          await tester.pumpAndSettle();
          prefs.deny = true;
          await controller.setReaderFontSize(16);
          await tester.pumpAndSettle();
          prefs.deny = false;
          await controller.setReaderFontSize(20);
          await tester.pumpAndSettle();
          expect(find.text('Existing'), findsOneWidget);
          messenger.hideCurrentSnackBar();
          await tester.pumpAndSettle();
          expect(find.text(LaunchStrings.notSaved), findsNothing);
          prefs.deny = true;
          await controller.setGlossEnabled(false);
          await tester.pumpAndSettle();
          expect(find.text(LaunchStrings.notSaved), findsOneWidget);
          messenger.hideCurrentSnackBar();
          await tester.pumpAndSettle();
          await tester.tap(find.text(LingferStrings.tabSettings).last);
          await tester.pumpAndSettle();
          final retry = find.text(LaunchStrings.retrySave);
          expect(retry, findsOneWidget);
          await tester.ensureVisible(retry);
          await tester.tap(retry);
          await tester.pumpAndSettle();
          expect(find.text(LaunchStrings.stillUnsaved), findsOneWidget);
          prefs.deny = false;
          await tester.ensureVisible(retry);
          await tester.tap(retry);
          await tester.pumpAndSettle();
          expect(retry, findsNothing);
          expect(prefs.getBool('lingfer.v2.gloss_enabled'), isFalse);
          expect(tester.takeException(), isNull);
        } finally {
          debugDefaultTargetPlatformOverride = null;
          await tester.pumpWidget(const SizedBox());
          await tester.pumpAndSettle();
        }
      },
    );
  }
}
