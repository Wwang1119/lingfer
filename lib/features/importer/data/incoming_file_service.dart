import 'dart:async';
import 'dart:io';

import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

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
  const IncomingFileRejected({
    required this.title,
    required this.message,
  });

  final String title;
  final String message;
}

/// Coordinates files received from WeChat / system "Open With" (`Phase B`),
/// supporting both cold start (`consumePendingEvents`) and warm `onNewIntent`.
class IncomingFileService {
  IncomingFileService({
    required ImportService importService,
    MethodChannel? channel,
    bool forceChannelForTesting = false,
  })  : _importService = importService,
        _channel = channel ?? const MethodChannel('lingfer/incoming_files'),
        _forceChannelForTesting = forceChannelForTesting;

  final ImportService _importService;
  final MethodChannel _channel;
  final bool _forceChannelForTesting;
  final StreamController<IncomingFileOutcome> _outcomes =
      StreamController<IncomingFileOutcome>.broadcast();
  bool _initialized = false;

  Stream<IncomingFileOutcome> get outcomes => _outcomes.stream;

  Future<void> initialize() async {
    if (_initialized) {
      return;
    }
    _initialized = true;
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'onIncomingEvent' && call.arguments is Map) {
        await handleRawEvent(
          Map<String, dynamic>.from(call.arguments as Map<dynamic, dynamic>),
        );
      }
    });

    if (_forceChannelForTesting || Platform.isAndroid || Platform.isIOS) {
      try {
        final pending =
            await _channel.invokeListMethod<dynamic>('consumePendingEvents');
        if (pending != null) {
          for (final raw in pending) {
            if (raw is Map) {
              await handleRawEvent(
                Map<String, dynamic>.from(raw),
              );
            }
          }
        }
      } catch (_) {
        // Channel unavailable in headless unit tests.
      }
    }
  }

  Future<void> handleRawEvent(Map<String, dynamic> event) async {
    final errorCode = event['error'] as String?;
    if (errorCode != null && errorCode.isNotEmpty) {
      final String message;
      switch (errorCode) {
        case 'unsupported_format':
          message = LingferStrings.unsupportedIncomingMessage;
        case 'file_too_large':
          message = LingferStrings.incomingTooLargeMessage;
        default:
          message = LingferStrings.incomingReadFailedMessage;
      }
      _outcomes.add(
        IncomingFileRejected(
          title: LingferStrings.unsupportedIncomingTitle,
          message: message,
        ),
      );
      return;
    }

    final filePath = event['path'] as String?;
    final displayName = (event['displayName'] as String? ?? '').trim();
    if (filePath == null || filePath.isEmpty) {
      return;
    }

    final tempFile = File(filePath);
    try {
      final bookId = await _importService.importFromFile(
        tempFile,
        overrideTitle: displayName.isNotEmpty ? displayName : null,
        preferFilenameAsTitle: true,
      );
      _outcomes.add(IncomingBookReady(bookId));
    } on LingferError catch (err) {
      _outcomes.add(
        IncomingFileRejected(
          title: LingferStrings.unsupportedIncomingTitle,
          message: err.userMessage,
        ),
      );
    } catch (_) {
      _outcomes.add(
        const IncomingFileRejected(
          title: LingferStrings.unsupportedIncomingTitle,
          message: LingferStrings.incomingReadFailedMessage,
        ),
      );
    } finally {
      try {
        if (tempFile.existsSync()) {
          await tempFile.delete();
        }
      } catch (_) {
        // Ignore temp file cleanup failure.
      }
    }
  }

  void dispose() {
    _outcomes.close();
  }
}

final incomingFileServiceProvider = Provider<IncomingFileService>((ref) {
  final svc = IncomingFileService(
    importService: ref.watch(importServiceProvider),
  );
  ref.onDispose(svc.dispose);
  return svc;
});
