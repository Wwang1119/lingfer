import 'dart:io';

import 'package:flutter/cupertino.dart';

import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';

/// Auto-generated book cover on brand navy `#162841` when a book has no cover image.
class GeneratedBookCover extends StatelessWidget {
  const GeneratedBookCover({
    required this.title,
    this.author,
    this.coverPath,
    this.aspectRatio = 0.7,
    super.key,
  });

  final String title;
  final String? author;
  final String? coverPath;
  final double aspectRatio;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final hasLocalCover =
        coverPath != null && coverPath!.isNotEmpty && File(coverPath!).existsSync();

    return AspectRatio(
      aspectRatio: aspectRatio,
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: LingferTokens.coverNavy,
          borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
          border: Border.all(color: palette.divider),
        ),
        child: hasLocalCover
            ? Image.file(
                File(coverPath!),
                fit: BoxFit.cover,
                errorBuilder: (_, _, _) => _TypographicCover(
                  title: title,
                  author: author,
                ),
              )
            : _TypographicCover(
                title: title,
                author: author,
              ),
      ),
    );
  }
}

class _TypographicCover extends StatelessWidget {
  const _TypographicCover({
    required this.title,
    this.author,
  });

  final String title;
  final String? author;

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.all(LingferTokens.space12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Container(
            width: LingferTokens.space24,
            height: LingferTokens.space4,
            decoration: BoxDecoration(
              color: LingferTokens.coverInkMuted,
              borderRadius: BorderRadius.circular(LingferTokens.space4),
            ),
          ),
          const SizedBox(height: LingferTokens.space12),
          Expanded(
            child: Text(
              title,
              maxLines: 4,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontFamily: LingferTokens.bodySerifFamily,
                color: LingferTokens.coverInk,
                fontSize: LingferTokens.fontSizeCardTitle,
                fontWeight: FontWeight.w600,
                height: 1.3,
              ),
            ),
          ),
          if (author != null && author!.trim().isNotEmpty) ...<Widget>[
            const SizedBox(height: LingferTokens.space8),
            Text(
              author!,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: LingferTokens.coverInkMuted,
                fontSize: LingferTokens.fontSizeCaption,
              ),
            ),
          ],
        ],
      ),
    );
  }
}
