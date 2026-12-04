import 'dart:async';
import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show ScaffoldMessenger, SnackBar;
import 'package:flutter/services.dart';

import '../models/book.dart';
import '../models/vocabulary_level.dart';
import '../services/imported_file_store.dart';
import '../services/scan_book_store.dart';
import '../screens/scan/scan_reader_page.dart';
import '../screens/reading/pdf_reader_page.dart';
import '../screens/reading/reading_screen.dart';
import '../widgets/level_action_sheet.dart';
import 'app_state.dart';
import '../features/companion/companion_shell.dart';

final GlobalKey<NavigatorState> lensNavigatorKey = GlobalKey<NavigatorState>();

class LensAppHost extends StatefulWidget {
  const LensAppHost({super.key, required this.state});

  final AppState state;

  @override
  State<LensAppHost> createState() => _LensAppHostState();
}

class _LensAppHostState extends State<LensAppHost> {
  static const MethodChannel _fileOpenChannel = MethodChannel(
    'lingfer/file_open',
  );

  final List<String> _pendingOpenPaths = <String>[];
  bool _flushScheduled = false;
  String? _lastOpenedPath;
  bool _sharedPdfScheduled = false;
  bool _sharedPdfRefresh = false;
  String? _activeSharedPdf;
  CupertinoPageRoute<void>? _sharedPdfRoute;

  @override
  void initState() {
    super.initState();

    _fileOpenChannel.setMethodCallHandler((call) async {
      if (call.method == 'sharedPdfReady') {
        _scheduleSharedPdfs();
        return;
      }
      if (call.method != 'openFile') return;
      final arg = call.arguments;
      if (arg is! String || arg.isEmpty) return;
      _enqueueExternalOpen(arg);
    });

    _schedulePendingFlush();
    _scheduleSharedPdfs();
  }

  @override
  void dispose() {
    _fileOpenChannel.setMethodCallHandler(null);
    super.dispose();
  }

  void _scheduleSharedPdfs() {
    if (defaultTargetPlatform != TargetPlatform.android) return;
    _sharedPdfRefresh = true;
    if (_sharedPdfScheduled) return;
    _sharedPdfScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_openSharedPdfs());
    });
    WidgetsBinding.instance.ensureVisualUpdate();
  }

  Future<void> _openSharedPdfs() async {
    try {
      do {
        _sharedPdfRefresh = false;
        final paths = await _fileOpenChannel.invokeListMethod<String>(
          'pendingSharedPdfs',
        );
        if (paths == null || paths.isEmpty || !mounted) continue;
        await widget.state.initialize();
        if (!mounted) return;
        Book? newest;
        for (final path in paths) {
          if (path.toLowerCase().endsWith('.pdf') && File(path).existsSync()) {
            if (!mounted) return;
            final existing = widget.state.shelf
                .where((book) => book.locator == path)
                .firstOrNull;
            newest = existing ?? _newSharedBook(path);
            if (existing == null) await widget.state.addToShelf(newest);
          }
          await _fileOpenChannel.invokeMethod<void>(
            'acknowledgeSharedPdf',
            path,
          );
        }
        if (!mounted || newest == null) continue;
        final navigator = lensNavigatorKey.currentState;
        if (navigator == null) continue;
        if (_activeSharedPdf == newest.locator &&
            _sharedPdfRoute?.isCurrent == true) {
          continue;
        }
        final book = newest;
        final route = CupertinoPageRoute<void>(
          builder: (_) => PdfReaderPage(book: book),
        );
        _activeSharedPdf = book.locator;
        _sharedPdfRoute = route;
        unawaited(navigator.push(route));
      } while (mounted && _sharedPdfRefresh);
    } on MissingPluginException {
      // Android file opening is supplied by the full application host.
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.maybeOf(
          context,
        )?.showSnackBar(const SnackBar(content: Text('资料未能导入，请从文件来源重新打开。')));
      }
    } finally {
      _sharedPdfScheduled = false;
      if (mounted && _sharedPdfRefresh) _scheduleSharedPdfs();
    }
  }

  Book _newSharedBook(String path) {
    final base = Book.fromLocalPath(path, defaultLevel: VocabularyLevel.cet4);
    final existingKeys = widget.state.shelf
        .map((book) => book.stableKey)
        .toSet();
    var book = base;
    var suffix = 2;
    while (existingKeys.contains(book.stableKey)) {
      book = Book(
        title: '${base.title} (${suffix++})',
        author: base.author,
        defaultLevel: base.defaultLevel,
        source: base.source,
        locator: base.locator,
      );
    }
    return book;
  }

  void _enqueueExternalOpen(String path) {
    _pendingOpenPaths.add(path);
    _schedulePendingFlush();
  }

  void _openFileFromExternal(String path) {
    final lower = path.toLowerCase();
    if (!lower.endsWith('.txt') &&
        !lower.endsWith('.epub') &&
        !lower.endsWith('.docx') &&
        !lower.endsWith('.pdf') &&
        !lower.endsWith('.png') &&
        !lower.endsWith('.jpg') &&
        !lower.endsWith('.jpeg') &&
        !lower.endsWith('.heic') &&
        !lower.endsWith('.webp')) {
      return;
    }
    if (_lastOpenedPath == path) return;
    _lastOpenedPath = path;

    // When invoked via Finder, the file may be security-scoped. We rely on the
    // native side to startAccessingSecurityScopedResource().
    if (!File(path).existsSync()) return;

    final navigator = lensNavigatorKey.currentState;
    if (navigator == null) {
      _pendingOpenPaths.add(path);
      _schedulePendingFlush();
      return;
    }

    () async {
      await widget.state.initialize();
      if (!mounted) return;
      final ctx = lensNavigatorKey.currentContext;
      VocabularyLevel? level;
      if (ctx == null || !ctx.mounted) {
        level = VocabularyLevel.cet4;
      } else {
        level = await showVocabularyLevelActionSheet(
          ctx,
          selected: VocabularyLevel.cet4,
          message: '通过 Finder 打开文件时，请选择这本书的目标难度。',
        );
        if (level == null) return;
      }

      final originalName = path.split(Platform.pathSeparator).last;
      final title = originalName.replaceAll(
        RegExp(
          r'\.(txt|epub|docx|pdf|png|jpg|jpeg|heic|webp)$',
          caseSensitive: false,
        ),
        '',
      );
      late final Book book;
      if (lower.endsWith('.png') ||
          lower.endsWith('.jpg') ||
          lower.endsWith('.jpeg') ||
          lower.endsWith('.heic') ||
          lower.endsWith('.webp')) {
        final doc = await ScanBookStore.create(
          title: title.isEmpty ? ScanBookStore.defaultTitle() : title,
          firstImagePath: path,
        );
        book = Book(
          title: doc.title,
          author: '图片导入',
          defaultLevel: level,
          source: BookSource.localFile,
          locator: doc.path,
          coverFilePath: doc.coverPath,
        );
      } else {
        final storedPath = await ImportedFileStore.ingest(path);
        book = Book(
          title: title.isEmpty ? originalName : title,
          author: '本地导入',
          defaultLevel: level,
          source: BookSource.localFile,
          locator: storedPath,
        );
      }

      // Persist into shelf so it appears in Tab 1.
      await widget.state.addToShelf(book);
      if (book.isScanDocument) {
        navigator.push(
          CupertinoPageRoute<void>(
            builder: (_) => ScanReaderPage(
              scanDocumentPath: book.locator,
              initialLevel: book.defaultLevel,
              bookTitle: book.title,
              sourceLabel: book.author,
            ),
          ),
        );
      } else if (lower.endsWith('.pdf')) {
        navigator.push(
          CupertinoPageRoute<void>(builder: (_) => PdfReaderPage(book: book)),
        );
      } else {
        navigator.push(
          CupertinoPageRoute<void>(builder: (_) => ReadingScreen(book: book)),
        );
      }
    }();
  }

  void _schedulePendingFlush() {
    if (_flushScheduled) return;
    _flushScheduled = true;
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _flushScheduled = false;
      if (_pendingOpenPaths.isEmpty) return;
      final pending = List<String>.from(_pendingOpenPaths);
      _pendingOpenPaths.clear();
      for (final path in pending) {
        _openFileFromExternal(path);
      }
    });
  }

  @override
  Widget build(BuildContext context) {
    return const CompanionShell();
  }
}
