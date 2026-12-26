import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/core/db/providers.dart';
import 'package:lingfer/features/importer/data/import_service.dart';
import 'package:lingfer/features/library/data/booklist_repository.dart';
import 'package:lingfer/features/library/ui/booklist_sheet.dart';
import 'package:lingfer/features/lexicon/data/lexicon_repository.dart';
import 'capture.dart';

void main() {
  setUpAll(preparePreviewFonts);
  testWidgets('real catalogue and glossary at phone and compact sizes', (
    tester,
  ) async {
    final db = AppDatabase.inMemory();
    addTearDown(db.close);
    final repository = BooklistRepository(
      importService: ImportService(booksDao: db.booksDao),
    );
    addTearDown(repository.dispose);
    final items = (await tester.runAsync(repository.loadCatalog))!;
    final lexicon = SqliteLexiconRepository.openFile(
      dbPath: 'assets/lexicon/lexicon.db',
      stopwords: File('assets/lexicon/stopwords.txt').readAsLinesSync().toSet(),
    );
    addTearDown(lexicon.close);
    addTearDown(tester.view.reset);
    tester.view.devicePixelRatio = 1;
    try {
      for (final (layout, size, theme, scale) in [
        ('phone', const Size(390, 812), LingferThemeKind.sepia, 1.0),
        ('compact', const Size(320, 640), LingferThemeKind.dark, 1.4),
        ('landscape', const Size(790, 375), LingferThemeKind.light, 1.0),
      ]) {
        debugDefaultTargetPlatformOverride = layout == 'phone'
            ? TargetPlatform.iOS
            : TargetPlatform.android;
        tester.view.physicalSize = size;
        await tester.pumpWidget(
          ProviderScope(
            overrides: [
              appDatabaseProvider.overrideWithValue(db),
              lexiconDataSourceProvider.overrideWith((_) async => lexicon),
              booklistCatalogProvider.overrideWith((_) async => items),
            ],
            child: previewApp(
              kind: theme,
              scale: scale,
              child: Scaffold(
                body: Align(
                  alignment: Alignment.bottomCenter,
                  child: BooklistBottomSheet(onBookOpened: (_) {}),
                ),
              ),
            ),
          ),
        );
        await capture(tester, 'shelf-$layout');
        final gift = find.text(items.first.title).last;
        await tester.ensureVisible(gift);
        await tester.tap(gift);
        await capture(tester, 'excerpt-$layout');
        await tester.pumpWidget(const SizedBox.shrink());
        await tester.pumpAndSettle();
      }
    } finally {
      debugDefaultTargetPlatformOverride = null;
    }
  });
}
