part of 'legacy_recovery_sheet.dart';

Text _detail(String value, LingferPalette palette, {Color? color}) => Text(
  value,
  style: TextStyle(
    fontSize: LingferTokens.fontSizeCaption + 1,
    height: 1.5,
    color: color ?? palette.inkSecondary,
  ),
);

Text _name(String value, LingferPalette palette) => Text(
  value,
  style: TextStyle(
    fontSize: LingferTokens.fontSizeBody,
    fontWeight: FontWeight.w600,
    color: palette.ink,
    height: 1.35,
  ),
);

class _LegacyList extends StatelessWidget {
  const _LegacyList({required this.items, required this.onOpen});
  final List<V1UnsupportedPreservedFile> items;
  final ValueChanged<V1UnsupportedPreservedFile> onOpen;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return ListView.separated(
      key: const PageStorageKey('legacy_files'),
      shrinkWrap: true,
      primary: false,
      padding: EdgeInsets.zero,
      itemCount: items.length + 1,
      separatorBuilder: (_, _) => const SizedBox(height: LingferTokens.space12),
      itemBuilder: (_, n) {
        if (n == 0) return _detail(LegacyStrings.introduction, palette);
        final file = items[n - 1];
        return Semantics(
          button: true,
          child: LingferSurfaceCard(
            key: Key('legacy_item_$n'),
            onTap: () => onOpen(file),
            child: Row(
              children: [
                Icon(
                  file.isScan
                      ? CupertinoIcons.photo_on_rectangle
                      : CupertinoIcons.doc_text,
                  color: palette.brand,
                ),
                const SizedBox(width: LingferTokens.space12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      _name(file.label, palette),
                      const SizedBox(height: LingferTokens.space4),
                      _detail(
                        file.isScan
                            ? LegacyStrings.scanDetail
                            : LegacyStrings.document,
                        palette,
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: LingferTokens.space8),
                Icon(
                  CupertinoIcons.chevron_forward,
                  color: palette.inkSecondary,
                  size: 16,
                ),
              ],
            ),
          ),
        );
      },
    );
  }
}

class _LegacyDetails extends StatelessWidget {
  const _LegacyDetails({
    required this.controller,
    required this.item,
    required this.pages,
    required this.busy,
    required this.failed,
    required this.message,
    required this.onSave,
    required this.onRetry,
    required this.onRecognize,
    required this.onStop,
    required this.onBack,
  });
  final ScrollController controller;
  final V1UnsupportedPreservedFile item;
  final PreservedPages? pages;
  final bool busy, failed;
  final String? message;
  final void Function(LegacyOriginal file, int? number) onSave;
  final VoidCallback onRetry, onRecognize, onBack;
  final VoidCallback? onStop;

  String _info(LegacyOriginal file) {
    final type = p.extension(file.leaf).substring(1).toUpperCase();
    final size = file.size < 1024
        ? '${file.size} B'
        : file.size < 1024 * 1024
        ? '${(file.size / 1024).toStringAsFixed(1)} KiB'
        : '${(file.size / (1024 * 1024)).toStringAsFixed(1)} MiB';
    final folder = switch (file.folder) {
      LegacyFolder.imported => LegacyStrings.folderImported,
      LegacyFolder.scans => LegacyStrings.folderScans,
      LegacyFolder.documents => LegacyStrings.folderDocuments,
    };
    final date = file.modified.toLocal();
    return '$type · $size · $folder\n${date.year} 年 ${date.month} 月 ${date.day} 日';
  }

  List<Widget> _header(LingferPalette palette) {
    final found = pages?.nonNulls.length ?? 0;
    final doc = item.isScan ? null : pages?.singleOrNull;
    return [
      Semantics(header: true, child: _name(item.label, palette)),
      if (busy && pages == null)
        const Center(child: CupertinoActivityIndicator()),
      if (message != null)
        Semantics(
          liveRegion: true,
          child: _detail(
            message!,
            palette,
            color: failed ? palette.danger : palette.brand,
          ),
        ),
      if (onStop != null)
        LingferSecondaryButton(label: LingferStrings.cancel, onPressed: onStop),
      if (doc != null) ...[
        _detail(_info(doc), palette),
        _detail(LegacyStrings.docHint, palette),
        LingferPrimaryButton(
          key: const Key('legacy_save_doc'),
          label: LegacyStrings.save,
          onPressed: busy ? null : () => onSave(doc, null),
        ),
      ],
      if (item.isScan && pages?.isNotEmpty == true) ...[
        _detail(LegacyStrings.scanSummary(found, pages!.length), palette),
        if (found > 0)
          LingferPrimaryButton(
            key: const Key('legacy_scan_rebuild'),
            label: LegacyStrings.recognize,
            onPressed: busy ? null : onRecognize,
          ),
      ],
      if (failed || found == 0 && !busy)
        LingferSecondaryButton(
          label: LegacyStrings.retry,
          onPressed: busy ? null : onRetry,
        ),
    ];
  }

  Widget _page(int number, LegacyOriginal? image, LingferPalette palette) {
    return LingferSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _name(LegacyStrings.page(number), palette),
          const SizedBox(height: LingferTokens.space4),
          if (image == null)
            _detail(LegacyStrings.missingPage, palette)
          else ...[
            _detail(_info(image), palette),
            const SizedBox(height: LingferTokens.space8),
            Semantics(
              label: LegacyStrings.page(number),
              child: LingferSecondaryButton(
                key: Key('legacy_photo_$number'),
                label: LegacyStrings.save,
                onPressed: busy ? null : () => onSave(image, number),
              ),
            ),
          ],
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final header = _header(palette);
    final count = item.isScan ? pages?.length ?? 0 : 0;
    return ListView.separated(
      shrinkWrap: true,
      controller: controller,
      padding: EdgeInsets.zero,
      itemCount: header.length + count + 1,
      separatorBuilder: (_, _) => const SizedBox(height: LingferTokens.space12),
      itemBuilder: (_, index) {
        if (index < header.length) return header[index];
        final i = index - header.length;
        if (i < count) return _page(i + 1, pages![i], palette);
        return LingferSecondaryButton(
          label: LegacyStrings.close,
          onPressed: busy ? null : onBack,
        );
      },
    );
  }
}
