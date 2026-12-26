import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/strings.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/core/db/vocab_dao.dart';
import 'package:lingfer/features/lexicon/data/lexicon_repository.dart';
import 'package:lingfer/features/lexicon/domain/lexicon_models.dart';
import 'package:lingfer/features/reader/domain/reading_mode.dart';
import 'package:lingfer/features/reader/ui/connected_word_lookup_sheet.dart';
import 'package:lingfer/features/reader/ui/reader_sheets.dart';
import 'package:lingfer/features/reader/ui/word_lookup_loader.dart';

import '../../app/independent_profile.dart';
import 'lookup_fixture.dart';

const _word = TappedWordContext(
  surface: 'banks',
  lemma: 'banks',
  sentence: 'Both banks agreed.',
  paragraphId: 'p',
);

final _dictionary = InMemoryLexiconDataSource(
  entries: {'bank': fixtureWord.entry!},
  forms: {'banks': 'bank'},
);

Future<ProviderContainer> _open(
  WidgetTester tester,
  TargetPlatform platform,
  Future<LexiconDataSource> Function() load,
) async {
  tester.view.devicePixelRatio = 1;
  tester.view.physicalSize = platform == TargetPlatform.android
      ? const Size(320, 640)
      : const Size(740, 320);
  tester.platformDispatcher.textScaleFactorTestValue = 2;
  final db = AppDatabase.inMemory();
  final ai = AiClient(vocabDao: db.vocabDao, proxyUrl: '', appSecret: '');
  final scope = ProviderContainer(
    retry: (_, _) => null,
    overrides: [
      appDatabaseProvider.overrideWithValue(db),
      aiClientProvider.overrideWithValue(ai),
      lexiconDataSourceProvider.overrideWith((_) => load()),
    ],
  );
  addTearDown(() async {
    tester.view.reset();
    tester.platformDispatcher.clearTextScaleFactorTestValue();
    scope.dispose();
    ai.dispose();
    await db.close();
  });
  await tester.pumpWidget(
    UncontrolledProviderScope(
      container: scope,
      child: MaterialApp(
        theme: LingferAppTheme.buildMaterialTheme(
          LingferThemeKind.light,
        ).copyWith(platform: platform),
        home: Scaffold(
          body: Center(
            child: Consumer(
              builder: (context, ref, _) => TextButton(
                key: const Key('open'),
                onPressed: () => openReaderWordLookupSheet(
                  context: context,
                  ref: ref,
                  bookId: 'book',
                  wordCtx: _word,
                  savedVocabLemmas: const {},
                  activeMode: ReadingMode.study,
                  paragraphs: const [],
                  helper: null,
                  onTranslateParagraphFromLookup: (_) {},
                ),
                child: const Text('banks'),
              ),
            ),
          ),
        ),
      ),
    ),
  );
  await tester.tap(find.byKey(const Key('open')));
  await tester.pumpAndSettle();
  expect(tester.takeException(), isNull);
  return scope;
}

void main() {
  final card = find.byType(ConnectedWordLookupSheet);
  final loader = find.byType(WordLookupLoader);
  final retry = find.text(LingferLookupStrings.retryDictionary);
  final absent = find.text(LingferStrings.wordNotInDictionary);
  for (final platform in [TargetPlatform.android, TargetPlatform.iOS]) {
    testWidgets(
      '$platform a slow dictionary resolves the lemma before recording one lookup',
      (tester) async {
        final pending = Completer<LexiconDataSource>();
        final scope = await _open(tester, platform, () => pending.future);
        final db = scope.read(appDatabaseProvider);
        expect(find.text(LingferLookupStrings.preparing), findsOneWidget);
        expect(absent, findsNothing);
        expect(await db.select(db.vocabProfiles).get(), isEmpty);
        pending.complete(_dictionary);
        await tester.pumpAndSettle();
        expect(
          tester.widget<ConnectedWordLookupSheet>(card).contextInfo.lemma,
          'bank',
        );
        expect(find.text(fixtureWord.entry!.fullZh), findsOneWidget);
        expect((await db.select(db.vocabProfiles).get()).single.lemma, 'bank');
        expect(await db.vocabDao.getVocabProfile('banks'), isNull);
      },
    );
    testWidgets(
      '$platform dictionary failure supports in-place retry and no duplicate history',
      (tester) async {
        var calls = 0;
        final scope = await _open(tester, platform, () async {
          if (++calls == 1) throw StateError('fixture path');
          return _dictionary;
        });
        final db = scope.read(appDatabaseProvider);
        expect(absent, findsNothing);
        expect(find.textContaining('fixture path'), findsNothing);
        expect(
          find.text(LingferLookupStrings.dictionaryFailed),
          findsOneWidget,
        );
        expect(await db.select(db.vocabProfiles).get(), isEmpty);
        await revealLookup(tester, retry);
        await tester.tap(retry);
        await tester.pumpAndSettle();
        expect(calls, 2);
        expect(find.text(fixtureWord.entry!.fullZh), findsOneWidget);
        expect((await db.select(db.vocabProfiles).get()).single.lemma, 'bank');
        expect(card, findsOneWidget);
      },
    );
  }

  testWidgets(
    'dismissal drops the delayed result without opening a card or writing history',
    (tester) async {
      final pending = Completer<LexiconDataSource>();
      final scope = await _open(
        tester,
        TargetPlatform.iOS,
        () => pending.future,
      );
      final db = scope.read(appDatabaseProvider);
      await tester.binding.handlePopRoute();
      await tester.pumpAndSettle();
      expect(loader, findsNothing);
      pending.complete(_dictionary);
      await tester.pumpAndSettle();
      expect(card, findsNothing);
      expect(await db.select(db.vocabProfiles).get(), isEmpty);
    },
  );

  testWidgets('a delayed result never reaches a different profile', (
    tester,
  ) async {
    final pending = Completer<LexiconDataSource>();
    final scope = await _open(
      tester,
      TargetPlatform.android,
      () => pending.future,
    );
    final original = scope.read(appDatabaseProvider);
    final next = independentProfile();
    addTearDown(next.close);
    final ai = scope.read(aiClientProvider);
    scope.updateOverrides([
      appDatabaseProvider.overrideWithValue(next),
      aiClientProvider.overrideWithValue(ai),
      lexiconDataSourceProvider.overrideWith((_) => pending.future),
    ]);
    pending.complete(_dictionary);
    await tester.pumpAndSettle();
    expect(find.text(LingferLookupStrings.profileChanged), findsOneWidget);
    expect(card, findsNothing);
    expect(await original.select(original.vocabProfiles).get(), isEmpty);
    expect(await next.select(next.vocabProfiles).get(), isEmpty);
  });
}
