import 'dart:io';

import 'package:flutter/cupertino.dart';

import '../../app/strings.dart';
import '../../app/theme/app_theme.dart';
import '../../app/theme/tokens.dart';
import '../../core/storage/book_storage_paths.dart';

/// 3-tier physical hardcover book cover (`Phase D` + editorial binding polish):
/// 1. Extracted EPUB cover or rendered PDF page-1 thumbnail (`coverPath`)
/// 2. Crisp `PDF` badge overlay for academic PDF documents
/// 3. 6-palette low-saturation clothbound cover with asymmetric spine corners,
///    hinge groove highlight, and soft elevation shadow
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

  static const BorderRadius _bookRadius = BorderRadius.only(
    topLeft: Radius.circular(4.5),
    bottomLeft: Radius.circular(4.5),
    topRight: Radius.circular(11.5),
    bottomRight: Radius.circular(11.5),
  );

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
    final isDark = palette.brightness == Brightness.dark;
    final resolvedCoverPath = BookStoragePaths.resolvePath(coverPath);
    final hasLocalCover =
        resolvedCoverPath != null && File(resolvedCoverPath).existsSync();
    final clothColor = resolveClothColor(title);
    final isPdf = sourceType == 'pdf';

    return AspectRatio(
      aspectRatio: aspectRatio,
      child: DecoratedBox(
        decoration: BoxDecoration(
          borderRadius: _bookRadius,
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: isDark ? const Color(0x52000000) : const Color(0x1E162841),
              blurRadius: 14,
              offset: const Offset(0, 6),
            ),
            if (!isDark)
              const BoxShadow(
                color: Color(0x10162841),
                blurRadius: 3,
                offset: Offset(0, 1.5),
              ),
          ],
        ),
        child: Container(
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: clothColor,
            borderRadius: _bookRadius,
            border: Border.all(
              color: hasLocalCover ? palette.divider : const Color(0x1FFFFFFF),
              width: 0.75,
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: <Widget>[
              if (hasLocalCover)
                Image.file(
                  File(resolvedCoverPath),
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) =>
                      _ClothboundTypographicCover(title: title, author: author),
                )
              else
                _ClothboundTypographicCover(title: title, author: author),
              // Realistic hardcover binding hinge & specular spine edge
              const Positioned(
                left: 0,
                top: 0,
                bottom: 0,
                width: 11,
                child: DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: LinearGradient(
                      colors: <Color>[
                        Color(0x30FFFFFF),
                        Color(0x28000000),
                        Color(0x05000000),
                        Color(0x1CFFFFFF),
                        Color(0x18000000),
                      ],
                      stops: <double>[0.0, 0.22, 0.55, 0.78, 1.0],
                    ),
                  ),
                ),
              ),
              if (isPdf)
                Positioned(
                  top: 7,
                  right: 7,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: BoxDecoration(
                      color: LingferTokens.coverBadgeBg,
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(
                        color: const Color(0x24FFFFFF),
                        width: 0.5,
                      ),
                    ),
                    child: const Text(
                      LingferStrings.pdfCornerBadge,
                      textScaler: TextScaler.noScaling,
                      style: TextStyle(
                        color: LingferTokens.coverInk,
                        fontSize: 9.5,
                        fontWeight: FontWeight.w700,
                        letterSpacing: 0.5,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ClothboundTypographicCover extends StatelessWidget {
  const _ClothboundTypographicCover({required this.title, this.author});

  static const _ink = TextStyle(
    inherit: false,
    letterSpacing: 0,
    fontFamily: LingferTokens.bodySerifFamily,
    fontFamilyFallback: LingferTokens.displaySerifFallback,
    fontWeight: FontWeight.w600,
    color: LingferTokens.coverInk,
    height: 1.25,
  );

  // Typeset the decorative jacket independently of the accessible title below.
  // Long Latin words should move as a unit. Use the imprint for titles that
  // cannot fit at even the smallest readable cover size.
  double? _jacketFont(String name, double available, double initial) {
    final runs = RegExp(r"[a-zA-ZÀ-ÿ0-9’'-]+").allMatches(name);
    final painter = TextPainter(textDirection: TextDirection.ltr, maxLines: 1);
    var widest = 0.0;
    try {
      for (final run in runs) {
        painter.text = TextSpan(
          text: run.group(0),
          style: _ink.copyWith(fontSize: initial),
        );
        painter.layout();
        if (painter.width > widest) widest = painter.width;
      }
      if (widest <= available - 2) return initial;
      final scaled = initial * (available - 2) / widest;
      return scaled < 8.5 ? null : scaled;
    } finally {
      painter.dispose();
    }
  }

  final String title;
  final String? author;

  @override
  Widget build(BuildContext context) {
    return DecoratedBox(
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
          colors: <Color>[
            Color(0x12FFFFFF),
            Color(0x00000000),
            Color(0x1A000000),
          ],
        ),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          if (constraints.maxWidth < 80 || constraints.maxHeight < 108) {
            return _MiniBinding(title: title);
          }
          final compact = constraints.maxWidth < 92;
          final available = constraints.maxWidth - (compact ? 21 : 29);
          final name = title.trim().characters.take(140).toString();
          final size = _jacketFont(
            name,
            available,
            compact ? 10.5 : LingferTokens.fontSizeCaption + 1,
          );
          if (size == null) return _MiniBinding(title: name);
          final byline = author?.trim() ?? '';
          final authorSize = compact ? 9.2 : 10.8;
          final surname = byline.split(RegExp(r'\s+')).last;
          final shortByline =
              byline.length * authorSize * .6 > available &&
                  surname.characters.length >= 3
              ? surname
              : byline;
          return Padding(
            padding: EdgeInsets.fromLTRB(
              compact ? 13 : 17,
              compact ? 9 : 13,
              compact ? 8 : 12,
              compact ? 8 : 12,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: <Widget>[
                Container(
                  width: compact ? 15 : 22,
                  height: 1.6,
                  decoration: BoxDecoration(
                    color: const Color(0x78F7F5EF),
                    borderRadius: BorderRadius.circular(1),
                  ),
                ),
                SizedBox(height: compact ? 5 : 8),
                Expanded(
                  child: Text(
                    name,
                    textScaler: TextScaler.noScaling,
                    maxLines: 4,
                    overflow: TextOverflow.ellipsis,
                    style: _ink.copyWith(fontSize: size),
                  ),
                ),
                if (byline.isNotEmpty) ...<Widget>[
                  const SizedBox(height: 4),
                  Text(
                    shortByline,
                    textScaler: TextScaler.noScaling,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontFamily: LingferTokens.bodySerifFamily,
                      fontFamilyFallback: LingferTokens.displaySerifFallback,
                      color: LingferTokens.coverInkMuted,
                      fontSize: authorSize,
                      letterSpacing: 0.15,
                    ),
                  ),
                ],
              ],
            ),
          );
        },
      ),
    );
  }
}

/// The full title and author are already next to this decorative thumbnail.
/// A two-letter imprint stays legible where a four-line title would be clipped.
class _MiniBinding extends StatelessWidget {
  const _MiniBinding({required this.title});
  final String title;

  String get _initials {
    final words = title
        .split(RegExp(r'\s+'))
        .where(
          (w) =>
              w.isNotEmpty &&
              !const {
                'a',
                'an',
                'the',
                'of',
                'in',
                'and',
                'to',
              }.contains(w.toLowerCase()),
        )
        .toList();
    if (words.length > 1) {
      return words.take(2).map((w) => w.characters.first.toUpperCase()).join();
    }
    return (words.firstOrNull ?? title.trim()).characters
        .take(2)
        .toString()
        .toUpperCase();
  }

  @override
  Widget build(BuildContext context) {
    return ExcludeSemantics(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(11, 7, 6, 7),
        child: DecoratedBox(
          decoration: BoxDecoration(
            border: Border.symmetric(
              horizontal: BorderSide(
                color: LingferTokens.coverInk.withValues(alpha: .55),
                width: .7,
              ),
            ),
          ),
          child: Center(
            child: FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                _initials,
                textScaler: TextScaler.noScaling,
                style: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w600,
                  fontFamily: LingferTokens.bodySerifFamily,
                  fontFamilyFallback: LingferTokens.displaySerifFallback,
                  color: LingferTokens.coverInk,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
