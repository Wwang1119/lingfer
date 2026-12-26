import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:path/path.dart' as p;

import '../../../app/legacy_strings.dart';
import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/errors/app_error.dart';
import '../../../shared/widgets/widgets.dart';
import '../../importer/data/legacy_folders.dart';
import '../../importer/data/legacy_recovery.dart';
import '../../importer/data/scan_import_service.dart';
import '../../importer/data/v1_migration_service.dart';
import '../../learning_sync/domain/learning_scope.dart';
import '../../settings/data/reading_prefs.dart';
import 'scan_confirmation.dart';

part 'legacy_recovery_list.dart';

/// Reopen a dismissed notice from Settings. A signed-in, separate shelf
/// must never learn the names or number of the guest's old files.
class SettingsLegacyRecovery extends ConsumerWidget {
  const SettingsLegacyRecovery({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (ref.watch(activeProfileProvider) != null) {
      return const SizedBox.shrink();
    }
    final existing = ref
        .watch(v1MigrationReportProvider)
        .asData
        ?.value
        .unsupportedPreserved;
    if (existing == null || existing.isEmpty) return const SizedBox.shrink();
    return Padding(
      padding: const EdgeInsets.only(bottom: LingferTokens.space16),
      child: LingferSecondaryButton(
        key: const Key('settings_legacy_recovery'),
        label: LegacyStrings.entry(existing.length),
        icon: CupertinoIcons.folder,
        onPressed: () => LegacyRecoverySheet.show(context, existing),
      ),
    );
  }
}

class LegacyRecoverySheet extends ConsumerStatefulWidget {
  const LegacyRecoverySheet({required this.items, super.key});
  final List<V1UnsupportedPreservedFile> items;

  static Future<void> show(
    BuildContext context,
    List<V1UnsupportedPreservedFile> items,
  ) async {
    if (items.isEmpty ||
        ProviderScope.containerOf(
              context,
              listen: false,
            ).read(activeProfileProvider) !=
            null) {
      return;
    }
    await LingferBottomSheetShell.show<void>(
      context: context,
      builder: (_) => LegacyRecoverySheet(items: List.unmodifiable(items)),
    );
  }

  @override
  ConsumerState<LegacyRecoverySheet> createState() => _RecoveryState();
}

class _RecoveryState extends ConsumerState<LegacyRecoverySheet> {
  V1UnsupportedPreservedFile? _selected;
  PreservedPages? _pages;
  String? _message;
  bool _failed = false;
  bool _busy = false;
  bool _revoked = false;
  ScanCancelToken? _scan;
  final _scroll = ScrollController();

  bool get _guest =>
      mounted && !_revoked && ref.read(activeProfileProvider) == null;
  bool get _current => _guest && ModalRoute.of(context)?.isCurrent == true;

  @override
  void dispose() {
    _scan?.cancel();
    _scroll.dispose();
    super.dispose();
  }

  void _top() {
    if (_scroll.hasClients) _scroll.jumpTo(0);
  }

  void _back() {
    if (!_current) return;
    if (_busy) {
      _scan?.cancel();
      return;
    }
    if (_selected == null) {
      Navigator.of(context).pop();
      return;
    }
    setState(() {
      _selected = null;
      _pages = null;
      _message = null;
    });
    _top();
  }

  Future<void> _run(
    Future<void> Function(LegacyRecovery store) operation,
    String failure,
  ) async {
    if (!_current || _busy) return;
    setState(() {
      _busy = true;
      _failed = false;
      _message = null;
    });
    try {
      await operation(ref.read(legacyRecoveryProvider));
    } on LingferError catch (e) {
      _message = e.userMessage;
      _failed = true;
    } catch (_) {
      _message = failure;
      _failed = true;
    } finally {
      _scan = null;
      if (_guest) {
        setState(() => _busy = false);
        if (_failed) _top();
      }
    }
  }

  Future<void> _inspect(V1UnsupportedPreservedFile item) => _run((store) async {
    _selected = item;
    _pages = null;
    _top();
    final pages = await store.inspect(item);
    if (!_guest) return;
    _pages = pages;
    if (pages.isEmpty || !item.isScan && pages.singleOrNull == null) {
      _message = LegacyStrings.unavailable;
      _failed = true;
    }
  }, LegacyStrings.loadFailed);

  Future<void> _save(LegacyOriginal file, int? number) => _run((store) async {
    _message = LegacyStrings.saving;
    final saved = await store.saveCopy(file, current: () => _current);
    if (!_guest) return;
    _message = !saved
        ? LegacyStrings.cancelled
        : number == null
        ? LegacyStrings.saved
        : LegacyStrings.pageSaved(number);
    _top();
  }, LegacyStrings.failed);

  Future<void> _recognize() => _run((store) async {
    final pages = _pages!;
    final originals = pages.nonNulls.toList();
    if (originals.isEmpty) return;
    final numbers = [
      for (final (i, file) in pages.indexed)
        if (file != null) i + 1,
    ];
    final name = LegacyStrings.copyTitle(_selected!.label);
    final service = ref.read(scanImportServiceProvider);
    final language = scanLanguageNotice(
      ref.read(readingPrefsProvider).readingLanguage,
      false,
    );
    final approved = await showLingferPlatformAlertDialog(
      context: context,
      title: LegacyStrings.restoreTitle,
      message: LegacyStrings.restoreInfo(
        originals.length,
        pages.length,
        language,
      ),
      confirmLabel: LegacyStrings.start,
      cancelLabel: LingferStrings.cancel,
    );
    if (approved != true || !_current) return;
    final token = ScanCancelToken();
    setState(() {
      _scan = token;
      _message = LingferShelfStrings.scan(0, originals.length);
    });
    _top();
    final paths = await store.localImages(originals);
    if (!_current || !identical(ref.read(scanImportServiceProvider), service)) {
      _message = LegacyStrings.noChange;
      return;
    }
    final id = await service.recoverLegacyScan(
      imagePaths: paths,
      legacyPageNumbers: numbers,
      title: name,
      cancelToken: token,
      confirmPartial: (missing, count) async {
        if (!_current || token.isCancelled) return false;
        final keep = await confirmPartialScan(context, missing, count);
        return keep && _current && !token.isCancelled;
      },
      onProgress: (done, total) {
        if (_guest) {
          setState(() => _message = LingferShelfStrings.scan(done, total));
        }
      },
    );
    _message = id == null ? LegacyStrings.noChange : LegacyStrings.recovered;
  }, LingferShelfStrings.scanFailed);

  Widget _stale() {
    _revoked = true;
    _scan?.cancel();
    if (ModalRoute.isCurrentOf(context) == true) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ModalRoute.of(context)?.isCurrent == true) {
          Navigator.of(context).maybePop();
        }
      });
    }
    return const LingferBottomSheetShell(
      child: Text(LegacyStrings.exportStopped),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (ref.watch(activeProfileProvider) != null || _revoked) return _stale();
    final item = _selected;
    return PopScope(
      canPop: item == null && !_busy,
      onPopInvokedWithResult: (popped, _) {
        if (!popped) _back();
      },
      child: LingferBottomSheetShell(
        title: LegacyStrings.title,
        maxHeightFactor: .92,
        trailing: CupertinoButton(
          minimumSize: const Size.square(LingferTokens.minTouchTarget),
          padding: EdgeInsets.zero,
          onPressed: _busy ? null : _back,
          child: Icon(
            item == null ? CupertinoIcons.xmark : CupertinoIcons.chevron_back,
            semanticLabel: item == null
                ? LingferStrings.close
                : LegacyStrings.close,
            color: LingferAppTheme.paletteOf(context).brand,
          ),
        ),
        child: item == null
            ? _LegacyList(items: widget.items, onOpen: _inspect)
            : _LegacyDetails(
                controller: _scroll,
                item: item,
                pages: _pages,
                busy: _busy,
                failed: _failed,
                message: _message,
                onSave: _save,
                onRetry: () => _inspect(item),
                onRecognize: _recognize,
                onStop: _scan?.cancel,
                onBack: _back,
              ),
      ),
    );
  }
}
