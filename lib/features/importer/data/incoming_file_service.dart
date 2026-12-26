import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../../../app/strings.dart';
import '../../../core/errors/app_error.dart';
import 'import_service.dart';

sealed class IncomingFileOutcome {
  const IncomingFileOutcome();
}

class IncomingBookReady extends IncomingFileOutcome {
  const IncomingBookReady(this.bookId);
  final String bookId;
}

class IncomingFileRejected extends IncomingFileOutcome {
  const IncomingFileRejected({required this.title, required this.message});

  final String title;
  final String message;
}

/// Coordinates files received from WeChat / system "Open With" (`Phase B`),
/// supporting both cold start (`consumePendingEvents`) and warm `onNewIntent`.
class IncomingFileService {
  IncomingFileService({
    required ImportService importService,
    MethodChannel? channel,
    Future<Directory> Function()? stagingDirectory,
    bool forceChannelForTesting = false,
  }) : _importService = importService,
       _stagingDirectory = stagingDirectory ?? _nativeStagingDirectory,
       _channel = channel ?? const MethodChannel('lingfer/incoming_files'),
       _forceChannelForTesting = forceChannelForTesting;

  final ImportService _importService;
  final MethodChannel _channel;
  final bool _forceChannelForTesting;
  final StreamController<IncomingFileOutcome> _outcomes =
      StreamController<IncomingFileOutcome>.broadcast();
  final Future<Directory> Function() _stagingDirectory;
  bool _initialized = false;
  bool _disposed = false;
  Future<void> _queue = Future<void>.value();

  Stream<IncomingFileOutcome> get outcomes => _outcomes.stream;

  static Future<Directory> _nativeStagingDirectory() async {
    final base = Platform.isAndroid
        ? await getTemporaryDirectory()
        : Directory.systemTemp;
    return Directory(p.join(base.path, 'incoming_imports'));
  }

  Future<void> initialize() async {
    if (_initialized || _disposed) return;
    _initialized = true;
    final early = <Map<String, dynamic>>[];
    var draining = true;
    _channel.setMethodCallHandler((call) async {
      if (_disposed || call.method != 'onIncomingEvent') return;
      final event = _decode(call.arguments);
      if (draining) {
        early.add(event);
      } else {
        await handleRawEvent(event);
      }
    });

    try {
      if (_forceChannelForTesting || Platform.isAndroid || Platform.isIOS) {
        final pending = await _channel.invokeListMethod<dynamic>(
          'consumePendingEvents',
        );
        for (final raw in pending ?? const <dynamic>[]) {
          await handleRawEvent(_decode(raw));
        }
      }
    } on MissingPluginException {
      // No native inbox in headless tests or on desktop.
    } on PlatformException {
      _reject('read_failed');
    } finally {
      draining = false;
      await Future.wait(early.map(handleRawEvent));
    }
  }

  static Map<String, dynamic> _decode(Object? raw) => raw is Map
      ? {
          for (final key in ['error', 'path', 'displayName', 'extension'])
            key: raw[key],
        }
      : {'error': 'read_failed'};

  void _reject(String errorCode, [String? detail]) {
    if (_disposed) return;
    final message =
        detail ??
        switch (errorCode) {
          'unsupported_format' => LingferStrings.unsupportedIncomingMessage,
          'file_too_large' => LingferStrings.incomingTooLargeMessage,
          _ => LingferStrings.incomingReadFailedMessage,
        };
    _outcomes.add(
      IncomingFileRejected(
        title: switch (errorCode) {
          'unsupported_format' => LingferStrings.unsupportedIncomingTitle,
          'file_too_large' => '文件过大',
          _ => '无法导入文件',
        },
        message: message,
      ),
    );
  }

  // Never read or delete a file supplied outside this app's direct staging
  // directory, even if an event provides a valid-looking display name.
  Future<File?> _stagedFile(String path) async {
    if (!p.isAbsolute(path) ||
        p.split(path).contains('..') ||
        await FileSystemEntity.type(path, followLinks: false) !=
            FileSystemEntityType.file) {
      return null;
    }
    final staging = await _stagingDirectory();
    if (await FileSystemEntity.type(staging.path, followLinks: false) !=
        FileSystemEntityType.directory) {
      return null;
    }
    final root = await staging.resolveSymbolicLinks();
    final resolved = await File(path).resolveSymbolicLinks();
    if (!p.equals(p.dirname(resolved), root)) return null;
    return File(resolved);
  }

  /// Serialize warm and cold imports so multiple large files never decode concurrently.
  Future<void> handleRawEvent(Map<String, dynamic> event) {
    return _queue = _queue.then((_) => _process(event));
  }

  Future<void> _process(Map<String, dynamic> event) async {
    final error = event['error'];
    if (error != null && error != '') {
      _reject(error is String ? error : 'read_failed');
      return;
    }
    final path = event['path'];
    File? staged;
    try {
      staged = path is String ? await _stagedFile(path) : null;
      if (staged == null) {
        _reject('read_failed');
        return;
      }
      if (_disposed) return;
      if (await staged.length() > 150 * 1024 * 1024) {
        _reject('file_too_large');
        return;
      }
      final rawName = event['displayName'];
      final title = rawName is String
          ? rawName
                .replaceAll(
                  RegExp(r'[\x00-\x1F\x7F\u202A-\u202E\u2066-\u2069]'),
                  '',
                )
                .trim()
          : '';
      final bookId = await _importService.importFromFile(
        staged,
        overrideTitle: title.isEmpty ? '导入文档' : title,
        preferFilenameAsTitle: true,
        cancelled: () => _disposed,
      );
      if (!_disposed) _outcomes.add(IncomingBookReady(bookId));
    } on LingferError catch (err) {
      _reject(
        err.kind == LingferErrorKind.unsupportedFormat
            ? 'unsupported_format'
            : 'read_failed',
        err.userMessage,
      );
    } on ImportCancelled {
      // Provider closed while decoding the staged copy.
    } catch (_) {
      _reject('read_failed');
    } finally {
      if (staged != null) {
        try {
          final safe = await _stagedFile(staged.path);
          await safe?.delete();
        } catch (_) {
          // The system can remove cached files independently.
        }
      }
    }
  }

  void dispose() {
    if (_disposed) return;
    _disposed = true;
    if (_initialized) _channel.setMethodCallHandler(null);
    unawaited(_outcomes.close());
  }
}

final incomingFileServiceProvider = Provider<IncomingFileService>((ref) {
  final svc = IncomingFileService(
    importService: ref.watch(importServiceProvider),
  );
  ref.onDispose(svc.dispose);
  return svc;
});
