import 'dart:io';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart'
    show
        InteractiveViewer,
        Material,
        ReorderableDelayedDragStartListener,
        showDialog;
import 'package:path/path.dart' as p;

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/selectable_action.dart';

class ScanPageTile extends StatelessWidget {
  const ScanPageTile({
    required this.path,
    required this.index,
    required this.count,
    required this.onRemove,
    required this.onMove,
    super.key,
  });

  final String path;
  final int index;
  final int count;
  final VoidCallback onRemove;
  final ValueChanged<int> onMove;
  int get page => index + 1;

  void _inspect(BuildContext context) {
    final label = LingferShelfStrings.photoPage(page, count);
    showDialog<void>(
      context: context,
      builder: (dialog) {
        final palette = LingferAppTheme.paletteOf(dialog);
        return Material(
          color: palette.background,
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsetsDirectional.only(start: 16, end: 4),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        label,
                        style: TextStyle(
                          color: palette.ink,
                          fontSize: LingferTokens.fontSizeBody,
                        ),
                      ),
                    ),
                    CupertinoButton(
                      minimumSize: const Size.square(48),
                      padding: EdgeInsets.zero,
                      onPressed: () => Navigator.of(dialog).pop(),
                      child: Icon(
                        CupertinoIcons.xmark,
                        color: palette.brand,
                        semanticLabel: LingferStrings.close,
                      ),
                    ),
                  ],
                ),
              ),
              Expanded(
                child: InteractiveViewer(
                  maxScale: 5,
                  child: SizedBox.expand(
                    child: Image(
                      image: ResizeImage(
                        FileImage(File(path)),
                        width: 1440,
                        height: 1920,
                        policy: ResizeImagePolicy.fit,
                      ),
                      fit: BoxFit.contain,
                      semanticLabel: label,
                      errorBuilder: (_, _, _) => Center(
                        child: Padding(
                          padding: const EdgeInsets.all(20),
                          child: Text(
                            LingferShelfStrings.unreadablePhoto,
                            style: TextStyle(color: palette.inkSecondary),
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _image(BuildContext context, LingferPalette palette) {
    final ratio = MediaQuery.devicePixelRatioOf(context).clamp(1.0, 3.5);
    return Container(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(LingferTokens.space12),
        border: Border.all(color: palette.divider),
      ),
      clipBehavior: Clip.antiAlias,
      child: Image(
        image: ResizeImage(
          FileImage(File(path)),
          width: (118 * ratio).ceil(),
          height: (164 * ratio).ceil(),
          policy: ResizeImagePolicy.fit,
        ),
        fit: BoxFit.cover,
        errorBuilder: (_, _, _) => _PlaceholderPreviewBody(
          fileName: p.basename(path),
          palette: palette,
        ),
      ),
    );
  }

  Widget _shift(LingferPalette palette, int delta) {
    final earlier = delta < 0;
    final enabled = earlier ? index > 0 : page < count;
    return CupertinoButton(
      key: Key('scan-move-$page-$delta'),
      minimumSize: const Size.square(48),
      padding: EdgeInsets.zero,
      onPressed: enabled ? () => onMove(index + delta) : null,
      child: Icon(
        earlier ? CupertinoIcons.arrow_left : CupertinoIcons.arrow_right,
        size: 19,
        color: enabled ? palette.brand : palette.divider,
        semanticLabel: LingferShelfStrings.movePhoto(page, earlier),
      ),
    );
  }

  Widget _remove() => Positioned(
    top: 0,
    right: 0,
    child: SelectableAction.button(
      key: ValueKey<String>('p1_photo_remove_$page'),
      label: LingferShelfStrings.removePhoto(page),
      onTap: onRemove,
      child: const SizedBox.square(
        dimension: 48,
        child: Center(
          child: DecoratedBox(
            decoration: BoxDecoration(
              color: LingferTokens.coverBadgeBg,
              shape: BoxShape.circle,
            ),
            child: SizedBox.square(
              dimension: 28,
              child: Icon(
                CupertinoIcons.xmark,
                size: 14,
                color: LingferTokens.coverInk,
              ),
            ),
          ),
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return Padding(
      padding: const EdgeInsetsDirectional.only(end: 12),
      child: Column(
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: ReorderableDelayedDragStartListener(
                    index: index,
                    enabled: count > 1,
                    child: SelectableAction.button(
                      key: Key('scan-inspect-$page'),
                      label: LingferShelfStrings.inspectPhoto(page),
                      onTap: () => _inspect(context),
                      child: _image(context, palette),
                    ),
                  ),
                ),
                PositionedDirectional(
                  start: 8,
                  bottom: 8,
                  child: IgnorePointer(
                    child: ExcludeSemantics(
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 2.5,
                        ),
                        decoration: BoxDecoration(
                          color: LingferTokens.coverBadgeBg,
                          borderRadius: BorderRadius.circular(8),
                        ),
                        child: Text(
                          '$page',
                          style: const TextStyle(
                            color: LingferTokens.coverInk,
                            fontSize: LingferTokens.fontSizeCaption - 1,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ),
                  ),
                ),
                _remove(),
              ],
            ),
          ),
          if (count > 1)
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [_shift(palette, -1), _shift(palette, 1)],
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
          Icon(CupertinoIcons.photo, size: 26, color: palette.inkSecondary),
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
