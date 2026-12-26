import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart'
    show LinearProgressIndicator, ScaffoldMessenger, SnackBar;
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/ai/ai_client.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';
import '../../../core/errors/app_error.dart';
import '../../../shared/widgets/widgets.dart';
import '../../importer/data/scan_import_service.dart';
import '../../library/ui/library_pickers.dart';
import '../../library/ui/photo_selection_preview_sheet.dart';
import '../../library/ui/scan_confirmation.dart';
import '../../settings/data/reading_prefs.dart';

class ScanAppendAction extends ConsumerStatefulWidget {
  const ScanAppendAction({
    required this.bookId,
    required this.onAppended,
    super.key,
  });

  final String bookId;
  final ValueChanged<AppendedScan> onAppended;

  @override
  ConsumerState<ScanAppendAction> createState() => _ScanAppendActionState();
}

class _ScanAppendActionState extends ConsumerState<ScanAppendAction> {
  bool _busy = false;

  void _notice(String text) {
    if (!mounted) return;
    ScaffoldMessenger.maybeOf(
      context,
    )?.showSnackBar(SnackBar(content: Text(text)));
  }

  Future<void> _pick() async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      final book = await ref.read(booksDaoProvider).getBookById(widget.bookId);
      if (!mounted) return;
      if (book == null || book.sourceType != 'scan') {
        _notice(LingferShelfStrings.appendLost);
        return;
      }
      final selected = await pickScanImages(ref, target: book);
      if (selected.isEmpty || !mounted) return;
      final service = ref.read(scanImportServiceProvider);
      final token = ScanCancelToken(preview: ref.read(aiClientProvider));
      final paths = await PhotoSelectionPreviewSheet.show(
        context: context,
        initialPaths: selected,
        append: true,
        notice: scanLanguageNotice(
          ref.read(readingPrefsProvider).readingLanguage,
          ref.read(aiClientProvider).isConfigured,
        ),
      );
      if (!mounted || paths == null || paths.isEmpty) return;
      if (ref.read(scanImportServiceProvider) != service) {
        _notice(LingferShelfStrings.scanChanged);
        return;
      }
      final result = await LingferBottomSheetShell.show<AppendedScan>(
        context: context,
        builder: (_) => _AppendProgress(
          book: book,
          imagePaths: paths,
          service: service,
          token: token,
        ),
      );
      if (mounted && result != null) widget.onAppended(result);
    } on PlatformException catch (error) {
      _notice(pickerFailure(error.code, fromCamera: false));
    } catch (_) {
      _notice(LingferShelfStrings.scanFailed);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return CupertinoButton(
      key: const Key('reader-append-scan'),
      minimumSize: const Size.square(48),
      padding: const EdgeInsets.symmetric(horizontal: LingferTokens.space8),
      onPressed: _busy ? null : _pick,
      child: Icon(
        CupertinoIcons.camera_on_rectangle,
        color: palette.brand,
        semanticLabel: LingferShelfStrings.appendScan,
      ),
    );
  }
}

class _AppendProgress extends StatefulWidget {
  const _AppendProgress({
    required this.book,
    required this.imagePaths,
    required this.service,
    required this.token,
  });

  final Book book;
  final List<String> imagePaths;
  final ScanImportService service;
  final ScanCancelToken token;

  @override
  State<_AppendProgress> createState() => _AppendProgressState();
}

class _AppendProgressState extends State<_AppendProgress> {
  ScanCancelToken get _token => widget.token;
  int _done = 0;
  String? _error;
  bool _declined = false;
  bool _running = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) _run();
    });
  }

  @override
  void dispose() {
    _token.cancel();
    super.dispose();
  }

  Future<void> _run() async {
    if (_running || !mounted || _token.isCancelled) return;
    _running = true;
    _declined = false;
    setState(() {
      _done = 0;
      _error = null;
    });
    try {
      final added = await widget.service.appendPages(
        bookId: widget.book.id,
        expected: widget.book,
        imagePaths: widget.imagePaths,
        cancelToken: _token,
        confirmPartial: (missing, readable) async {
          _declined = !await confirmPartialScan(context, missing, readable);
          return !_declined;
        },
        onProgress: (done, _) {
          if (mounted && !_token.isCancelled) setState(() => _done = done);
        },
      );
      if (!mounted || _token.isCancelled) return;
      if (added == null && !_declined) {
        setState(() => _error = LingferShelfStrings.appendLost);
        return;
      }
      Navigator.of(context).pop(added);
    } on LingferError catch (error) {
      if (mounted) setState(() => _error = error.userMessage);
    } catch (_) {
      if (mounted) setState(() => _error = LingferShelfStrings.scanFailed);
    } finally {
      _running = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    final total = widget.imagePaths.length;
    final palette = LingferAppTheme.paletteOf(context);
    return PopScope<AppendedScan>(
      onPopInvokedWithResult: (didPop, result) {
        if (didPop && result == null) _token.cancel();
      },
      child: LingferBottomSheetShell(
        title: LingferShelfStrings.appendScan,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(
                  _error ?? LingferShelfStrings.scan(_done, total),
                  textAlign: TextAlign.center,
                  style: TextStyle(color: palette.ink),
                ),
              ),
              const SizedBox(height: LingferTokens.space16),
              if (_error == null)
                LinearProgressIndicator(
                  value: _done / total,
                  color: palette.brand,
                  backgroundColor: palette.divider,
                )
              else if (_error != LingferShelfStrings.appendLost)
                LingferPrimaryButton(
                  label: LingferStrings.retry,
                  onPressed: _run,
                ),
              const SizedBox(height: LingferTokens.space8),
              CupertinoButton(
                onPressed: () {
                  _token.cancel();
                  Navigator.of(context).pop();
                },
                child: Text(
                  _error == null ? LingferStrings.cancel : LingferStrings.close,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
