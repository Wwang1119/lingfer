import 'dart:async';
import 'dart:convert';
import 'package:flutter/material.dart';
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
import 'package:lingfer/features/reader/domain/book_context_envelope.dart';
import 'package:lingfer/features/lexicon/domain/lexicon_models.dart';
import 'package:lingfer/features/reader/ui/connected_word_lookup_sheet.dart';
import 'package:lingfer/features/reader/domain/reading_mode.dart';
import 'package:lingfer/features/reader/ui/passage_comprehension_sheet.dart';

void main() {
  late AppDatabase db;
  final book = Book(
    id: 'b',
    title: 'Rivers',
    author: 'D',
    sourceType: 'pdf',
    filePath: 'example.pdf',
    addedAt: DateTime(2026),
    progressPercent: 0,
  );
  const chapters = [
    Chapter(id: 'first', bookId: 'b', index: 0, title: 'Introduction'),
    Chapter(id: 'later', bookId: 'b', index: 1, title: 'Later'),
  ];

  test(
    'late paragraphs, literal wildcards, same-page ambiguity and book isolation',
    () async {
      db = AppDatabase.inMemory();
      addTearDown(db.close);
      await db.into(db.books).insert(book);
      await db.batch((b) {
        b.insertAll(db.chapters, chapters);
        b.insertAll(
          db.paragraphs,
          List.generate(
            4206,
            (i) => Paragraph(
              id: 'p$i',
              bookId: book.id,
              index: i,
              chapterId: i < 4000 ? 'first' : 'later',
              sourcePdfPage: i ~/ 2,
              content: switch (i) {
                3 || 4202 => 'The bank was closed.',
                4 => '100%_true',
                5 => '100 other true',
                4203 => 'She needed a loan.',
                4204 || 4205 => 'Twins.',
                _ => 'An introduction $i.',
              },
            ),
          ),
        );
      });
      final builder = BookContextEnvelopeBuilder(readerDao: db.readerDao);
      Future<BookContextEnvelope> context(
        String text, {
        String? id,
        int? page,
        Book? source,
      }) => builder.build(
        book: source ?? book,
        chapters: chapters,
        targetPassage: text,
        style: ComprehensionGuideStyle.literary,
        anchorParagraphId: id,
        sourcePdfPage: page,
      );
      for (final resolved in [
        await context('The bank was closed.', id: 'p4202'),
        await context('The bank was closed.', page: 2101),
      ]) {
        expect(resolved.chapterPath, 'Later');
        expect(resolved.surroundingContext, contains('She needed a loan.'));
      }
      for (final detached in [
        await context('The bank was closed.'),
        await context('Twins.', page: 2102),
        await context(
          'The bank was closed.',
          id: 'p4202',
          source: book.copyWith(id: 'other'),
        ),
        await context('Absent quote'),
      ]) {
        expect(detached.chapterPath, isEmpty);
        expect(detached.surroundingContext, isEmpty);
        expect(detached.bookPrefix, isEmpty);
      }
      expect((await context('100%_true')).chapterPath, 'Introduction');
    },
  );
  testWidgets(
    'a lookup only sends with explicit consent and works from cache after revocation',
    (tester) async {
      db = AppDatabase.inMemory();
      addTearDown(db.close);
      var calls = 0;
      final api = AiClient(
        vocabDao: db.vocabDao,
        proxyUrl: 'https://api.lingfer.cn/v1/ai',
        appSecret: 'fixture',
        httpClient: MockClient((request) async {
          calls++;
          return http.Response.bytes(
            utf8.encode('{"sense_zh":"河岸","pos":"n."}'),
            200,
          );
        }),
      );
      addTearDown(api.dispose);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(360, 680);
      addTearDown(tester.view.reset);
      Future<void> open() async {
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              aiClientProvider.overrideWithValue(api),
            ],
            child: MaterialApp(
              theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.light),
              home: Scaffold(
                body: ConnectedWordLookupSheet(
                  bookId: book.id,
                  readingMode: ReadingMode.study,
                  initiallySaved: false,
                  onMarkedKnown: () {},
                  contextInfo: const TappedWordContext(
                    surface: 'bank',
                    lemma: 'bank',
                    sentence: 'They sat on the river bank.',
                    paragraphId: 'p',
                    entry: null,
                  ),
                ),
              ),
            ),
          ),
        );
        await tester.pumpAndSettle();
      }

      Future<void> privacy() async {
        await tester.ensureVisible(find.text('联网说明'));
        await tester.pumpAndSettle();
        await tester.tap(find.text('联网说明'));
        await tester.pumpAndSettle();
        expect(find.textContaining('DeepSeek'), findsOneWidget);
        expect(calls, 0);
      }

      Future<void> dismiss() async {
        await tester.tapAt(const Offset(16, 16));
        await tester.pumpAndSettle();
      }

      await open();
      await privacy();
      await dismiss();
      expect(api.aliyunAllowed, isFalse);
      expect(calls, 0);
      await privacy();
      final toggle = find.byKey(const Key('allow_aliyun_ai'));
      await tester.ensureVisible(toggle);
      await tester.pumpAndSettle();
      await tester.tap(toggle);
      await tester.pumpAndSettle();
      await dismiss();
      expect(calls, 1);
      expect(find.text('n. 河岸'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      api.allowAliyunForSession(false);
      await open();
      expect(calls, 1);
      expect(find.text('n. 河岸'), findsOneWidget);
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
    },
  );
  testWidgets(
    'switching the style twice during a live stream restores a working translation',
    (tester) async {
      db = AppDatabase.inMemory();
      addTearDown(db.close);
      await db.into(db.books).insert(book);
      final inflight = <Completer<http.Response>>[];
      final api = AiClient(
        vocabDao: db.vocabDao,
        proxyUrl: 'https://proxy.example.com',
        appSecret: 'test',
        httpClient: MockClient((request) async {
          final response = Completer<http.Response>();
          inflight.add(response);
          return response.future;
        }),
      );
      addTearDown(api.dispose);
      tester.view.devicePixelRatio = 1;
      tester.view.physicalSize = const Size(320, 640);
      addTearDown(tester.view.reset);
      await tester.pumpWidget(
        ProviderScope(
          overrides: [
            appDatabaseProvider.overrideWithValue(db),
            aiClientProvider.overrideWithValue(api),
          ],
          child: MaterialApp(
            theme: LingferAppTheme.buildMaterialTheme(LingferThemeKind.dark),
            home: Scaffold(
              body: PassageComprehensionSheet(
                book: book,
                chapters: chapters,
                selectedText: 'A quote.',
                readingMode: ReadingMode.study,
              ),
            ),
          ),
        ),
      );
      await tester.pump();
      await tester.pump();
      expect(inflight, hasLength(1));
      await tester.tap(find.text(LingferStrings.switchToNovelLens));
      await tester.pump();
      await tester.pump();
      expect(inflight, hasLength(2));
      await tester.tap(find.text(LingferStrings.switchToPaperLens));
      await tester.pump();
      await tester.pump();
      for (var i = inflight.length - 1; i >= 0; i--) {
        final frame = jsonEncode({
          'delta': jsonEncode({'translation_zh': 'response$i'}),
        });
        inflight[i].complete(
          http.Response('data: $frame\n\ndata: [DONE]\n\n', 200),
        );
      }
      await tester.pumpAndSettle();
      expect(inflight, hasLength(3));
      expect(find.text('response2'), findsOneWidget);
      expect(find.text('response0'), findsNothing);
      for (var i = 0; i < 8; i++) {
        if ((await db.select(db.aiCache).get()).isNotEmpty) break;
        await tester.pump(const Duration(milliseconds: 16));
      }
      final saved = await db.select(db.aiCache).get();
      await tester.pumpWidget(const SizedBox());
      await tester.pumpAndSettle();
      expect(saved, hasLength(1));
      expect(saved.single.value, contains('response2'));
    },
  );
}
