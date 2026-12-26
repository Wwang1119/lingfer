import 'dart:async';
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/features/reader/domain/reading_mode.dart';
import 'package:lingfer/features/reader/ui/passage_comprehension_sheet.dart';

const sourcePassage =
    'The sun had gone down, but there was still a pale glow on the river.';
const translatedPassage = '太阳已经落山，河面上却还留着一层淡淡的余晖。';
const partialPassage = '太阳已经落山';
const guidePassage = '日落之后，最后一点光依然映在河面上。';

class PassageFixture {
  final db = AppDatabase.inMemory();
  final held = StreamController<List<int>>();
  final requests = <String>[];
  late final AiClient ai;

  Future<void> mount(
    WidgetTester tester, {
    Size size = const Size(390, 812),
    double scale = 1,
    TargetPlatform platform = TargetPlatform.iOS,
    String passage = sourcePassage,
    bool holdFirst = false,
    bool enabled = true,
    int repeat = 1,
    GlobalKey? boundary,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    tester.view.padding = const FakeViewPadding(bottom: 26);
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    ai = AiClient(
      vocabDao: db.vocabDao,
      fixedInstallId: '550e8400-e29b-41d4-a716-446655440000',
      proxyUrl: 'https://api.lingfer.cn/v1/ai',
      appSecret: 'fixture',
      httpClient: MockClient.streaming((req, body) async {
        final task =
            (jsonDecode(await body.bytesToString()) as Map)['task'] as String;
        requests.add(task);
        if (holdFirst && requests.length == 1) {
          held.add(utf8.encode(_delta('{"translation_zh":"$partialPassage')));
          return http.StreamedResponse(held.stream, 200);
        }
        final content = task == 'contextual_translate'
            ? {
                'translation_zh': List.filled(
                  repeat,
                  translatedPassage,
                ).join('\n'),
              }
            : {
                'core_meaning': guidePassage,
                'role_in_context': '这句从天色写到水面，转向夜幕将至的河岸。',
                'key_points': [
                  {'span': 'still', 'explanation': '这里表示余晖尚未消失。'},
                ],
              };
        final payload = '${_delta(jsonEncode(content))}data: [DONE]\n\n';
        return http.StreamedResponse(Stream.value(utf8.encode(payload)), 200);
      }),
    )..allowAliyunForSession(enabled);
    addTearDown(() async {
      tester.view.reset();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      if (held.hasListener) await held.close();
      ai.dispose();
      await db.close();
    });
    final book = Book(
      id: 'passages',
      title: 'River Stories',
      author: '',
      sourceType: 'txt',
      filePath: 'river.txt',
      addedAt: DateTime(2026, 12, 26),
      progressPercent: 0,
    );
    await tester.pumpWidget(
      RepaintBoundary(
        key: boundary,
        child: ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            aiClientProvider.overrideWithValue(ai),
          ],
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: LingferAppTheme.buildMaterialTheme(
              platform == TargetPlatform.iOS
                  ? LingferThemeKind.light
                  : LingferThemeKind.sepia,
            ).copyWith(platform: platform),
            home: Scaffold(
              body: Builder(
                builder: (context) => Center(
                  child: TextButton(
                    onPressed: () => PassageComprehensionSheet.show(
                      context: context,
                      book: book,
                      chapters: const [],
                      selectedText: passage,
                      readingMode: ReadingMode.study,
                    ),
                    child: const Text('River Stories'),
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
    await tester.tap(find.text('River Stories'));
    await pumpPassage(tester);
  }

  String _delta(String delta) => 'data: ${jsonEncode({'delta': delta})}\n\n';
}

Future<void> pumpPassage(WidgetTester tester) async {
  await tester.pumpAndSettle();
  await tester.runAsync(
    () => Future<void>.delayed(const Duration(milliseconds: 40)),
  );
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
}

Future<void> tapPassage(WidgetTester tester, Finder target) async {
  await Scrollable.ensureVisible(tester.element(target), alignment: .5);
  await tester.pumpAndSettle();
  await tester.tap(target);
  await pumpPassage(tester);
}
