import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/features/importer/data/import_service.dart';
import 'package:lingfer/features/importer/domain/parsed_document.dart';
import 'package:lingfer/features/lexicon/data/lexicon_repository.dart';
import 'package:lingfer/features/lexicon/domain/lexicon_models.dart';
import 'package:lingfer/features/reader/ui/reader_screen.dart';
import 'package:lingfer/features/reader/ui/glossed_paragraph_text.dart';
import 'capture.dart';

void main() {
  setUpAll(preparePreviewFonts);
  testWidgets('reading and controls at compact width and on a wide canvas', (
    tester,
  ) async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    await ImportService(booksDao: db.booksDao).persistParsedDocument(
      bookId: 'sample',
      filePath: 'sample.epub',
      sourceType: 'epub',
      parsed: ParsedDocument(
        title: 'A River of Quiet Light',
        author: 'Sample',
        chapters: [
          for (var i = 1; i <= 3; i++)
            ParsedChapter(
              title: 'Chapter $i · The Crossing',
              paragraphs: const [
                'They sat on the river bank. The wind had almost fallen, and the very last of the light was slipping from the water.',
                'A solitary boat lay beneath the willows. On the opposite shore a lantern rose slowly, like a star that had forgotten how to climb.',
                '“Can you see it?” she whispered. He nodded and drew a small paper map from his pocket.',
                'On the map the river was only a thin blue thread. From the bank it looked wide enough to hold the whole sky.',
              ],
            ),
        ],
      ),
    );
    await db.booksDao.setHorizontalPaging('sample', true);
    await db.booksDao.updateBookReadingMode(
      bookId: 'sample',
      readingMode: 'study',
    );
    const words = {
      'bank': '河岸',
      'solitary': '孤独的',
      'willows': '柳树',
      'lantern': '提灯',
      'whispered': '低声说',
      'thread': '细线',
    };
    final dictionary = InMemoryLexiconDataSource(
      entries: {
        for (final e in words.entries)
          e.key: LexiconEntry(
            word: e.key,
            phonetic: e.key == 'bank' ? 'bæŋk' : '',
            level: 5,
            frq: 13000,
            shortZh: e.value,
            fullZh: 'n. ${e.value}',
          ),
      },
    );
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    try {
      for (final (layout, size, theme, scale) in [
        ('phone', const Size(390, 812), LingferThemeKind.sepia, 1.0),
        ('compact', const Size(320, 640), LingferThemeKind.dark, 1.4),
        ('wide', const Size(736, 620), LingferThemeKind.light, 1.0),
      ]) {
        debugDefaultTargetPlatformOverride = layout == 'compact'
            ? TargetPlatform.android
            : TargetPlatform.iOS;
        tester.view.physicalSize = size;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              lexiconDataSourceProvider.overrideWith((_) async => dictionary),
            ],
            child: previewApp(
              child: const ReaderScreen(bookId: 'sample'),
              kind: theme,
              scale: scale,
            ),
          ),
        );
        await tester.pumpAndSettle();
        await capture(tester, 'reader-$layout');
        final text = find
            .descendant(
              of: find.byType(GlossedParagraphText).first,
              matching: find.byType(RichText),
            )
            .first;
        final render = tester.renderObject<RenderParagraph>(text);
        final word = render
            .getBoxesForSelection(
              const TextSelection(baseOffset: 22, extentOffset: 26),
            )
            .first;
        await tester.tapAt(render.localToGlobal(word.toRect().center));
        await capture(tester, 'word-$layout');
        expect(find.textContaining('河岸'), findsWidgets);
        await tester.tapAt(const Offset(10, 4));
        await tester.pumpAndSettle();
        await tester.tapAt(Offset(size.width / 2, size.height - 20));
        await tester.pumpAndSettle();
        await capture(tester, 'controls-$layout');
        await tester.tap(
          find.byKey(const Key('reader_toolbar_typography_button')),
        );
        await capture(tester, 'layout-$layout');
        await tester.pumpWidget(const SizedBox());
        await tester.pumpAndSettle();
      }
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
