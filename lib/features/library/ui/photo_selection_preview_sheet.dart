import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:path/path.dart' as p;

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';

/// Preview confirmation sheet after selecting photos from the system picker (`P1`:
/// `从相册选取 -> 调系统选择器，选择后预览`). Lets the user inspect thumbnails,
/// remove unwanted pages, or cancel safely back to the bookshelf before OCR runs.
class PhotoSelectionPreviewSheet extends StatefulWidget {
  const PhotoSelectionPreviewSheet({
    required this.initialPaths,
    super.key,
  });

  final List<String> initialPaths;

  static Future<List<String>?> show({
    required BuildContext context,
    required List<String> initialPaths,
  }) {
    return LingferBottomSheetShell.show<List<String>>(
      context: context,
      useRootNavigator: true,
      builder: (_) => PhotoSelectionPreviewSheet(initialPaths: initialPaths),
    );
  }

  @override
  State<PhotoSelectionPreviewSheet> createState() =>
      _PhotoSelectionPreviewSheetState();
}

class _PhotoSelectionPreviewSheetState
    extends State<PhotoSelectionPreviewSheet> {
  late final List<String> _paths = List<String>.of(widget.initialPaths);

  void _removeAt(int index) {
    if (index < 0 || index >= _paths.length) return;
    HapticFeedback.lightImpact();
    setState(() => _paths.removeAt(index));
    if (_paths.isEmpty && mounted) {
      Navigator.of(context).pop(null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);

    return LingferBottomSheetShell(
      key: const Key('p1_photo_preview_sheet'),
      title: LingferStrings.photoPreviewTitle,
      maxHeightFactor: 0.76,
      trailing: CupertinoButton(
        padding: EdgeInsets.zero,
        minimumSize: const Size(48, 36),
        onPressed: () => Navigator.of(context).pop(null),
        child: Text(
          LingferStrings.cancel,
          style: TextStyle(
            color: palette.inkSecondary,
            fontSize: LingferTokens.fontSizeCaption + 1,
          ),
        ),
      ),
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              LingferStrings.photoPreviewCountSummary(_paths.length),
              style: TextStyle(
                color: palette.inkSecondary,
                fontSize: LingferTokens.fontSizeCaption,
                height: 1.45,
              ),
            ),
            const SizedBox(height: LingferTokens.space16),
            SizedBox(
              height: 164,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: _paths.length,
                separatorBuilder: (_, _) =>
                    const SizedBox(width: LingferTokens.space12),
                itemBuilder: (context, index) => _PhotoPreviewTile(
                  path: _paths[index],
                  pageNumber: index + 1,
                  palette: palette,
                  onRemove: () => _removeAt(index),
                ),
              ),
            ),
            const SizedBox(height: LingferTokens.space24),
            LingferPrimaryButton(
              key: const Key('p1_photo_preview_confirm'),
              label: LingferStrings.photoPreviewConfirmAction(_paths.length),
              onPressed: _paths.isEmpty
                  ? null
                  : () {
                      HapticFeedback.mediumImpact();
                      Navigator.of(context)
                          .pop(List<String>.unmodifiable(_paths));
                    },
            ),
          ],
        ),
      ),
    );
  }
}

class _PhotoPreviewTile extends StatelessWidget {
  const _PhotoPreviewTile({
    required this.path,
    required this.pageNumber,
    required this.palette,
    required this.onRemove,
  });

  final String path;
  final int pageNumber;
  final LingferPalette palette;
  final VoidCallback onRemove;

  @override
  Widget build(BuildContext context) {
    final file = File(path);
    final fileExists = file.existsSync();

    return SizedBox(
      width: 118,
      child: Stack(
        children: <Widget>[
          Positioned.fill(
            child: Container(
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: BorderRadius.circular(LingferTokens.space12),
                border: Border.all(color: palette.divider),
              ),
              clipBehavior: Clip.antiAlias,
              child: fileExists
                  ? Image.file(
                      file,
                      fit: BoxFit.cover,
                      errorBuilder: (_, _, _) => _PlaceholderPreviewBody(
                        fileName: p.basename(path),
                        palette: palette,
                      ),
                    )
                  : _PlaceholderPreviewBody(
                      fileName: p.basename(path),
                      palette: palette,
                    ),
            ),
          ),
          Positioned(
            left: 8,
            bottom: 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2.5),
              decoration: BoxDecoration(
                color: LingferTokens.coverBadgeBg,
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(
                '$pageNumber',
                style: const TextStyle(
                  color: LingferTokens.coverInk,
                  fontSize: LingferTokens.fontSizeCaption - 1,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
          Positioned(
            top: 6,
            right: 6,
            child: Semantics(
              button: true,
              label: LingferStrings.photoPreviewRemoveSemantics,
              child: GestureDetector(
                key: ValueKey<String>('p1_photo_remove_$pageNumber'),
                behavior: HitTestBehavior.opaque,
                onTap: onRemove,
                child: Container(
                  width: 26,
                  height: 26,
                  decoration: const BoxDecoration(
                    color: LingferTokens.coverBadgeBg,
                    shape: BoxShape.circle,
                  ),
                  child: const Icon(
                    CupertinoIcons.xmark,
                    size: 13,
                    color: LingferTokens.coverInk,
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _PlaceholderPreviewBody extends StatelessWidget {
  const _PlaceholderPreviewBody({
    required this.fileName,
    required this.palette,
  });

  final String fileName;
  final LingferPalette palette;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(LingferTokens.space8),
      child: Column(
        mainAxisAlignment: MainAxisAlignment.center,
        children: <Widget>[
          Icon(
            CupertinoIcons.photo,
            size: 26,
            color: palette.inkSecondary,
          ),
          const SizedBox(height: LingferTokens.space8),
          Text(
            fileName,
            maxLines: 2,
            textAlign: TextAlign.center,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: palette.inkSecondary,
              fontSize: LingferTokens.fontSizeCaption - 2,
            ),
          ),
        ],
      ),
    );
  }
}
