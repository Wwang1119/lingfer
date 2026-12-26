import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../importer/data/v1_migration_models.dart';

/// Bookshelf top status banners (`T4.2` & `G1 · 保护已有书库`):
/// - OCR scan import progress & cancellation;
/// - Migrated 1.2.9 books summary;
/// - Actionable retry card when a 1.2.9 book encountered a transient / low-disk error;
/// - Preserved unsupported legacy file notice (e.g. `.docx`) with conversion guidance;
/// - Immediate picker / import error banner.
class LibraryStatusBanners extends StatelessWidget {
  const LibraryStatusBanners({
    required this.scanProgressText,
    required this.migratedCount,
    required this.errorBanner,
    required this.onCancelScan,
    this.migrationReport,
    this.onRetryMigration,
    this.onDismissPreservedNotice,
    super.key,
  });

  final String? scanProgressText;
  final int migratedCount;
  final String? errorBanner;
  final VoidCallback onCancelScan;
  final V1MigrationReport? migrationReport;
  final VoidCallback? onRetryMigration;
  final VoidCallback? onDismissPreservedNotice;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final report = migrationReport;
    final hasRetry = report != null && report.hasRetryableFailures;
    final showPreserved = report != null && report.showUnsupportedNotice;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        if (scanProgressText != null) ...<Widget>[
          const SizedBox(height: LingferTokens.space12),
          LingferSurfaceCard(
            padding: const EdgeInsets.all(LingferTokens.space12),
            child: Row(
              children: <Widget>[
                const CupertinoActivityIndicator(),
                const SizedBox(width: LingferTokens.space12),
                Expanded(child: Text(scanProgressText!)),
                CupertinoButton(
                  padding: EdgeInsets.zero,
                  onPressed: onCancelScan,
                  child: const Text(LingferStrings.cancel),
                ),
              ],
            ),
          ),
        ],
        if (migratedCount > 0) ...<Widget>[
          const SizedBox(height: LingferTokens.space12),
          LingferSurfaceCard(
            padding: const EdgeInsets.all(LingferTokens.space12),
            child: Text(
              LingferStrings.migratedBooksBanner(migratedCount),
              style: TextStyle(
                color: palette.brand,
                fontSize: LingferTokens.fontSizeCaption,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
        if (hasRetry) ...<Widget>[
          const SizedBox(height: LingferTokens.space12),
          LingferSurfaceCard(
            key: const Key('v1_migration_retry_banner'),
            padding: const EdgeInsets.all(LingferTokens.space12),
            child: Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    _retryHint(report.retryableFailures),
                    style: TextStyle(
                      color: palette.danger,
                      fontSize: LingferTokens.fontSizeCaption,
                      height: 1.4,
                    ),
                  ),
                ),
                if (onRetryMigration != null) ...<Widget>[
                  const SizedBox(width: LingferTokens.space8),
                  CupertinoButton(
                    key: const Key('v1_migration_retry_button'),
                    padding: const EdgeInsets.symmetric(
                      horizontal: LingferTokens.space8,
                      vertical: LingferTokens.space4,
                    ),
                    minimumSize: const Size(44, 32),
                    onPressed: onRetryMigration,
                    child: Text(
                      '重试恢复',
                      style: TextStyle(
                        color: palette.brand,
                        fontSize: LingferTokens.fontSizeCaption,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ],
            ),
          ),
        ],
        if (showPreserved) ...<Widget>[
          const SizedBox(height: LingferTokens.space12),
          LingferSurfaceCard(
            key: const Key('v1_migration_preserved_banner'),
            padding: const EdgeInsets.all(LingferTokens.space12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Expanded(
                      child: Text(
                        _preservedSummaryText(report.unsupportedPreserved),
                        style: TextStyle(
                          color: palette.inkSecondary,
                          fontSize: LingferTokens.fontSizeCaption,
                          height: 1.42,
                        ),
                      ),
                    ),
                    if (onDismissPreservedNotice != null)
                      CupertinoButton(
                        key: const Key('v1_migration_preserved_dismiss'),
                        padding: const EdgeInsets.only(
                          left: LingferTokens.space8,
                        ),
                        minimumSize: const Size(44, 28),
                        onPressed: onDismissPreservedNotice,
                        child: Text(
                          '知道了',
                          style: TextStyle(
                            color: palette.brand,
                            fontSize: LingferTokens.fontSizeCaption,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ],
        if (errorBanner != null) ...<Widget>[
          const SizedBox(height: LingferTokens.space12),
          LingferSurfaceCard(
            padding: const EdgeInsets.all(LingferTokens.space12),
            child: Text(
              errorBanner!,
              style: TextStyle(
                color: palette.danger,
                fontSize: LingferTokens.fontSizeCaption,
              ),
            ),
          ),
        ],
      ],
    );
  }

  static String _retryHint(List<V1RetryableFailure> failures) {
    final first = failures.first;
    final count = failures.length > 1 ? '另有 ${failures.length - 1} 项尚未恢复。' : '';
    if (first.key.startsWith('asset:') ||
        first.key == 'legacy-shelf' ||
        first.key == 'legacy-vocabulary') {
      return '${first.reason}$count';
    }
    return '《${first.displayName}》尚未恢复，请检查存储空间和原文件后重试。$count';
  }

  static String _preservedSummaryText(
    List<V1UnsupportedPreservedFile> preserved,
  ) {
    final names = preserved.take(2).map((e) => '《${e.fileName}》').join('、');
    final suffix = preserved.length > 2 ? '等 ${preserved.length} 份文件' : '';
    if (preserved.any((e) => e.preservedPath.endsWith('.lingfer_scan.json'))) {
      return '已保留 $names$suffix 的原文件。旧扫描册中部分页面缺少文字，可在书架中重新导入原图识别。';
    }
    return '已保留 $names$suffix 的原文件。可转为 PDF、EPUB 或 TXT 后重新导入。';
  }
}
