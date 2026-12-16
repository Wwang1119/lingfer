import 'dart:io';

import 'package:flutter/cupertino.dart';

import '../../app/strings.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../core/storage/book_storage_paths.dart';

/// 3-tier book cover (`Phase D`):
/// 1. Extracted EPUB cover or rendered PDF page-1 thumbnail (`coverPath`)
/// 2. Crisp `PDF` badge overlay for academic PDF documents
/// 3. 6-palette low-saturation clothbound cover with spine crease & serif title
class GeneratedBookCover extends StatelessWidget {
  const GeneratedBookCover({
    required this.title,
    this.author,
    this.coverPath,
    this.sourceType,
    this.aspectRatio = 0.7,
    super.key,
  });

  final String title;
  final String? author;
  final String? coverPath;
  final String? sourceType;
  final double aspectRatio;

  static Color resolveClothColor(String title) {
    final palettes = LingferTokens.clothCoverPalettes;
    final norm = title.trim().toLowerCase();
    var hash = 5381;
    for (final code in norm.codeUnits) {
      hash = ((hash << 5) + hash) ^ code;
    }
    return palettes[(hash & 0x7fffffff) % palettes.length];
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final resolvedCoverPath = BookStoragePaths.resolvePath(coverPath);
    final hasLocalCover = resolvedCoverPath != null &&
        File(resolvedCoverPath).existsSync();
    final clothColor = resolveClothColor(title);
    final isPdf = sourceType == 'pdf';

    return AspectRatio(
      aspectRatio: aspectRatio,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: clothColor,
          borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
          border: Border.all(color: palette.divider),
        ),
        child: Stack(
          fit: StackFit.expand,
          children: <Widget>[
            if (hasLocalCover)
              Image.file(
                File(resolvedCoverPath),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _ClothboundTypographicCover(
                  title: title,
                  author: author,
                ),
              )
            else
              _ClothboundTypographicCover(
                title: title,
                author: author,
              ),
            // Subtle book-spine crease along the left binding edge
            const Positioned(
              left: 0,
              top: 0,
              bottom: 0,
              width: 9,
              child: DecoratedBox(
                decoration: BoxDecoration(
                  gradient: LinearGradient(
                    colors: <Color>[
                      LingferTokens.coverSpineShadow,
                      LingferTokens.coverSpineHighlight,
                    ],
                  ),
                ),
              ),
            ),
            if (isPdf)
              Positioned(
                top: LingferTokens.space8,
                right: LingferTokens.space8,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 2,
                  ),
                  decoration: BoxDecoration(
                    color: LingferTokens.coverBadgeBg,
                    borderRadius: BorderRadius.circular(LingferTokens.space4),
                  ),
                  child: const Text(
                    LingferStrings.pdfCornerBadge,
                    style: TextStyle(
                      color: LingferTokens.coverInk,
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.4,
                    ),
                  ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ClothboundTypographicCover extends StatelessWidget {
  const _ClothboundTypographicCover({
    required this.title,
    this.author,
  });

  final String title;
  final String? author;

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final compact = constraints.maxWidth < 92;
        return Padding(
          padding: EdgeInsets.fromLTRB(
            compact ? LingferTokens.space12 : LingferTokens.space16,
            compact ? LingferTokens.space8 : LingferTokens.space12,
            compact ? LingferTokens.space8 : LingferTokens.space12,
            compact ? LingferTokens.space8 : LingferTokens.space12,
          ),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Container(
                width: compact ? LingferTokens.space16 : LingferTokens.space24,
                height: 2,
                decoration: BoxDecoration(
                  color: LingferTokens.coverInkMuted,
                  borderRadius: BorderRadius.circular(2),
                ),
              ),
              SizedBox(
                height: compact ? LingferTokens.space4 : LingferTokens.space8,
              ),
              Expanded(
                child: Text(
                  title,
                  maxLines: 4,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontFamily: LingferTokens.bodySerifFamily,
                    color: LingferTokens.coverInk,
                    fontSize: compact ? 10.5 : LingferTokens.fontSizeCaption + 1,
                    fontWeight: FontWeight.w600,
                    height: 1.24,
                  ),
                ),
              ),
              if (author != null && author!.trim().isNotEmpty) ...<Widget>[
                const SizedBox(height: LingferTokens.space4),
                Text(
                  author!,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: LingferTokens.coverInkMuted,
                    fontSize: compact ? 9.5 : 11,
                  ),
                ),
              ],
            ],
          ),
        );
      },
    );
  }
}
