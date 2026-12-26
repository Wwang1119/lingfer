import 'package:flutter/cupertino.dart';

import '../../../app/legacy_strings.dart';
import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../importer/data/legacy_recovery.dart';
import '../../importer/data/v1_migration_models.dart';

/// Import notices live inside the shelf's primary scroll view. A long file
/// name or several unfinished migrations must not crowd out the books.
class LibraryStatusBanners extends StatelessWidget {
  const LibraryStatusBanners({
    required this.scanProgressText,
    required this.migratedCount,
    required this.errorBanner,
    required this.onCancelScan,
    this.migrationReport,
    this.migrationFailed = false,
    this.onRetryMigration,
    this.onOpenPreserved,
    this.onDismissPreservedNotice,
    this.onDismissError,
    super.key,
  });

  final String? scanProgressText;
  final int migratedCount;
  final String? errorBanner;
  final VoidCallback onCancelScan;
  final V1MigrationReport? migrationReport;
  final bool migrationFailed;
  final VoidCallback? onRetryMigration;
  final ValueChanged<List<V1UnsupportedPreservedFile>>? onOpenPreserved;
  final VoidCallback? onDismissPreservedNotice;
  final VoidCallback? onDismissError;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final report = migrationReport;
    final notices = [
      if (scanProgressText != null)
        _Notice(
          message: scanProgressText!,
          color: palette.ink,
          action: LingferStrings.cancel,
          onAction: onCancelScan,
          progress: true,
        ),
      if (errorBanner != null)
        _Notice(
          message: errorBanner!,
          color: palette.danger,
          action: LingferShelfStrings.gotIt,
          onAction: onDismissError,
        ),
      if (migrationFailed || (report?.hasRetryableFailures ?? false))
        _Notice(
          key: const Key('v1_migration_retry_banner'),
          message: migrationFailed
              ? LingferShelfStrings.restoreFailed
              : _retryHint(report!.retryableFailures),
          color: palette.danger,
          actionKey: const Key('v1_migration_retry_button'),
          action: LingferShelfStrings.retryRestore,
          onAction: onRetryMigration,
        ),
      if (report != null && report.showUnsupportedNotice)
        _Notice(
          key: const Key('v1_migration_preserved_banner'),
          message: LingferShelfStrings.preserved(
            report.unsupportedPreserved.map((e) => e.label).toList(),
            scan: report.unsupportedPreserved.any((e) => e.isScan),
          ),
          color: palette.inkSecondary,
          actionKey: const Key('v1_migration_preserved_dismiss'),
          action: LingferShelfStrings.gotIt,
          onAction: onDismissPreservedNotice,
          onOpen: onOpenPreserved == null
              ? null
              : () => onOpenPreserved!(report.unsupportedPreserved),
        ),
      if (migratedCount > 0)
        _Notice(
          message: LingferStrings.migratedBooksBanner(migratedCount),
          color: palette.brand,
        ),
    ];
    if (notices.isEmpty) return const SizedBox.shrink();
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (final notice in notices)
          Padding(
            padding: const EdgeInsets.only(bottom: LingferTokens.space12),
            child: notice,
          ),
      ],
    );
  }

  static String _retryHint(List<V1RetryableFailure> failures) {
    final first = failures.first;
    final count = failures.length > 1
        ? LingferShelfStrings.restoreOthers(failures.length - 1)
        : '';
    final message =
        first.key.startsWith('asset:') ||
            first.key == 'legacy-shelf' ||
            first.key == 'legacy-vocabulary'
        ? first.reason
        : LingferShelfStrings.restoreBook(first.displayName);
    return message + count;
  }
}

class _Notice extends StatelessWidget {
  const _Notice({
    required this.message,
    required this.color,
    this.action,
    this.actionKey,
    this.onAction,
    this.onOpen,
    this.progress = false,
    super.key,
  });
  final String message;
  final Color color;
  final String? action;
  final Key? actionKey;
  final VoidCallback? onAction;
  final VoidCallback? onOpen;
  final bool progress;

  Widget _message() {
    final text = Semantics(
      liveRegion: true,
      child: Text(
        message,
        style: TextStyle(
          color: color,
          fontSize: LingferTokens.fontSizeCaption,
          height: 1.42,
        ),
      ),
    );
    return progress
        ? Row(
            children: [
              const CupertinoActivityIndicator(),
              const SizedBox(width: LingferTokens.space12),
              Expanded(child: text),
            ],
          )
        : text;
  }

  @override
  Widget build(BuildContext context) {
    final description = _message();
    return LingferSurfaceCard(
      padding: const EdgeInsets.all(LingferTokens.space12),
      child: onAction == null
          ? description
          : LayoutBuilder(
              builder: (context, bounds) {
                final button = CupertinoButton(
                  key: actionKey,
                  minimumSize: const Size.square(LingferTokens.minTouchTarget),
                  padding: const EdgeInsets.symmetric(
                    horizontal: LingferTokens.space8,
                  ),
                  onPressed: onAction,
                  child: Text(
                    action!,
                    style: TextStyle(
                      color: LingferAppTheme.paletteOf(context).brand,
                      fontSize: LingferTokens.fontSizeCaption,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                );
                if (onOpen != null) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      description,
                      const SizedBox(height: LingferTokens.space8),
                      LingferSecondaryButton(
                        key: const Key('legacy_recovery_open'),
                        label: LegacyStrings.title,
                        onPressed: onOpen,
                      ),
                      Align(alignment: Alignment.centerRight, child: button),
                    ],
                  );
                }
                final unit = MediaQuery.textScalerOf(
                  context,
                ).scale(LingferTokens.fontSizeCaption);
                if (bounds.maxWidth < unit * 20) {
                  return Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      description,
                      Align(alignment: Alignment.centerRight, child: button),
                    ],
                  );
                }
                return Row(
                  children: [
                    Expanded(child: description),
                    const SizedBox(width: LingferTokens.space8),
                    button,
                  ],
                );
              },
            ),
    );
  }
}
