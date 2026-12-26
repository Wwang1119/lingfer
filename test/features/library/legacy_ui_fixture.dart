import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/app/theme/app_theme.dart';
import 'package:lingfer/app/theme/tokens.dart';
import 'package:lingfer/core/ai/ai_client.dart';
import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/features/importer/data/import_service.dart';
import 'package:lingfer/features/importer/data/legacy_folders.dart';
import 'package:lingfer/features/importer/data/legacy_recovery.dart';
import 'package:lingfer/features/importer/data/scan_import_service.dart';
import 'package:lingfer/features/importer/data/v1_migration_service.dart';
import 'package:lingfer/features/learning_sync/domain/learning_scope.dart';
import 'package:lingfer/features/library/ui/legacy_recovery_sheet.dart';

class LegacyFiles extends Fake implements LegacyRecovery {
  bool available = true;
  bool skip = false;
  bool fail = false;
  final copies = <String>[];
  final date = DateTime(2026, 10, 7, 13, 20);

  LegacyOriginal original(String name) => LegacyOriginal(
    folder: LegacyFolder.imported,
    leaf: name,
    size: 66432,
    modified: date,
  );

  @override
  Future<PreservedPages> inspect(V1UnsupportedPreservedFile item) async {
    if (item.isScan) return [original('p1.jpg'), null, original('p3.jpg')];
    return [available ? original('97916cbd_notes.docx') : null];
  }

  @override
  Future<bool> saveCopy(
    LegacyOriginal original, {
    required bool Function() current,
  }) async {
    if (!current()) return false;
    copies.add(original.leaf);
    if (fail) throw StateError('/sensitive/source');
    return !skip;
  }

  @override
  Future<List<String>> localImages(List<LegacyOriginal> originals) async => [
    for (final image in originals) image.leaf,
  ];
}

class _Shelf extends ActiveProfile {
  @override
  String? build() => null;
  void login() => state = 'account';
}

class RecoveryFixture {
  final db = AppDatabase.inMemory();
  final files = LegacyFiles();
  final _shelf = _Shelf();
  final reads = <String>[];
  Completer<String>? pending;
  static const example = V1MigrationReport(
    preservedNoticeDismissed: true,
    unsupportedPreserved: [
      V1UnsupportedPreservedFile(
        fileName: '阅读笔记与例句选编.docx',
        extension: '.docx',
        preservedPath: '/sensitive/97916cbd_notes.docx',
      ),
      V1UnsupportedPreservedFile(
        fileName: '课堂扫描册',
        extension: '.json',
        preservedPath: '/sensitive/scan.lingfer_scan.json',
      ),
    ],
  );
  late final ai = AiClient(vocabDao: db.vocabDao, proxyUrl: '', appSecret: '');
  late final scanner = ScanImportService(
    importService: ImportService(booksDao: db.booksDao),
    booksDao: db.booksDao,
    readerDao: db.readerDao,
    aiClient: ai,
    ocrExtractor: (path) async {
      reads.add(path);
      return pending == null ? 'Local text for $path' : await pending!.future;
    },
  );
  late final container = ProviderContainer(
    overrides: [
      legacyRecoveryProvider.overrideWithValue(files),
      v1MigrationReportProvider.overrideWith((_) async => example),
      activeProfileProvider.overrideWith(() => _shelf),
      scanImportServiceProvider.overrideWithValue(scanner),
    ],
  );

  Future<void> mount(
    WidgetTester tester,
    TargetPlatform platform, {
    GlobalKey? boundary,
    Size? size,
    double scale = 2,
    LingferThemeKind theme = LingferThemeKind.dark,
  }) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize =
        size ??
        (platform == TargetPlatform.android
            ? const Size(320, 580)
            : const Size(740, 320));
    tester.platformDispatcher.textScaleFactorTestValue = scale;
    addTearDown(() async {
      tester.view.reset();
      tester.platformDispatcher.clearTextScaleFactorTestValue();
      container.dispose();
      ai.dispose();
      await db.close();
    });
    await tester.pumpWidget(
      UncontrolledProviderScope(
        container: container,
        child: RepaintBoundary(
          key: boundary,
          child: MaterialApp(
            debugShowCheckedModeBanner: false,
            theme: LingferAppTheme.buildMaterialTheme(
              theme,
            ).copyWith(platform: platform),
            home: const Scaffold(body: Center(child: SettingsLegacyRecovery())),
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await press(tester, find.byKey(const Key('settings_legacy_recovery')));
  }

  Future<void> switchShelf(WidgetTester tester) async {
    _shelf.login();
    await tester.pumpAndSettle();
  }

  Future<void> press(WidgetTester tester, Finder widget) async {
    if (widget.evaluate().isEmpty) {
      final list = find
          .descendant(
            of: find.byType(LegacyRecoverySheet),
            matching: find.byType(Scrollable),
          )
          .first;
      await tester.scrollUntilVisible(
        widget,
        110,
        scrollable: list,
        maxScrolls: 30,
      );
      await tester.pumpAndSettle();
    }
    await Scrollable.ensureVisible(tester.element(widget), alignment: .5);
    await tester.pumpAndSettle();
    expect(widget.hitTestable(), findsOneWidget);
    await tester.tap(widget);
    await tester.pumpAndSettle();
    expect(tester.takeException(), isNull);
  }
}
