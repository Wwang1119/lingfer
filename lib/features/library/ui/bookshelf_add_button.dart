import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/ios_pull_down_menu.dart';

/// Four first-level bookshelf '+' actions (`P1 · 书架「＋」少点一次`).
enum BookshelfAddAction {
  importFile,
  cameraOcr,
  pickPhotos,
  browseCatalog;

  static BookshelfAddAction? tryParse(String raw) {
    for (final v in BookshelfAddAction.values) {
      if (v.name == raw) return v;
    }
    return null;
  }
}

/// Native iOS `UIMenu` section structure for the Bookshelf `+` button (`Scheme A`):
/// 3 import actions in section 1, inline native separator, `精选原著` in section 2.
List<List<IosPullDownMenuItem>> buildBookshelfNativeMenuSections() {
  return const <List<IosPullDownMenuItem>>[
    <IosPullDownMenuItem>[
      IosPullDownMenuItem(
        id: 'importFile',
        title: LingferStrings.p1ImportFile,
        sfSymbol: 'doc.badge.plus',
        fallbackSfSymbol: 'doc.text',
      ),
      IosPullDownMenuItem(
        id: 'cameraOcr',
        title: LingferStrings.p1CameraOcr,
        sfSymbol: 'camera.viewfinder',
        fallbackSfSymbol: 'camera',
      ),
      IosPullDownMenuItem(
        id: 'pickPhotos',
        title: LingferStrings.p1PickPhotos,
        sfSymbol: 'photo.on.rectangle.angled',
        fallbackSfSymbol: 'photo.on.rectangle',
      ),
    ],
    <IosPullDownMenuItem>[
      IosPullDownMenuItem(
        id: 'browseCatalog',
        title: LingferStrings.p1CuratedBooks,
        sfSymbol: 'books.vertical',
        fallbackSfSymbol: 'book.closed',
      ),
    ],
  ];
}

/// Tactile Bookshelf '+' button hosting native iOS `UIMenu` (`Scheme A`) with
/// live `45°` rotation & Oxford Navy active highlight while open.
class TactileBookshelfAddButton extends StatelessWidget {
  const TactileBookshelfAddButton({
    required this.anchorKey,
    required this.palette,
    required this.isWide,
    required this.isBusy,
    required this.showSpinner,
    required this.isMenuOpen,
    required this.onMenuVisibilityChanged,
    required this.onNativeActionSelected,
    required this.onFallbackTap,
    super.key,
  });

  final GlobalKey anchorKey;
  final LingferPalette palette;
  final bool isWide;
  final bool isBusy;
  final bool showSpinner;
  final bool isMenuOpen;
  final ValueChanged<bool> onMenuVisibilityChanged;
  final ValueChanged<String> onNativeActionSelected;
  final VoidCallback onFallbackTap;

  Widget _pill(BuildContext context) {
    final reduced = MediaQuery.disableAnimationsOf(context);
    final showLabel =
        isWide && MediaQuery.textScalerOf(context).scale(14) <= 23;
    final isDark = palette.brightness == Brightness.dark;
    final bg = isMenuOpen ? palette.brand : palette.surface;
    final fg = isMenuOpen ? palette.onBrand : palette.brand;

    return AnimatedScale(
      scale: isMenuOpen ? 0.94 : 1.0,
      duration: reduced ? Duration.zero : const Duration(milliseconds: 180),
      curve: Curves.easeOutCubic,
      child: AnimatedContainer(
        duration: reduced ? Duration.zero : const Duration(milliseconds: 200),
        curve: Curves.easeOutCubic,
        height: 40,
        constraints: const BoxConstraints(minWidth: 40),
        padding: EdgeInsets.symmetric(horizontal: showLabel ? 14 : 10),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(20),
          border: Border.all(
            color: isMenuOpen
                ? palette.brand
                : (isDark ? LingferTokens.darkSubtleBorder : palette.divider),
          ),
          boxShadow: <BoxShadow>[
            BoxShadow(
              color: isDark
                  ? LingferTokens.darkCardShadow
                  : LingferTokens.lightCardShadowAmbient,
              blurRadius: 16,
              offset: const Offset(0, 5),
            ),
          ],
        ),
        child: showSpinner
            ? const Center(child: CupertinoActivityIndicator())
            : Row(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: <Widget>[
                  AnimatedRotation(
                    turns: isMenuOpen ? 0.125 : 0.0,
                    duration: reduced
                        ? Duration.zero
                        : const Duration(milliseconds: 220),
                    curve: Curves.easeOutBack,
                    child: Icon(CupertinoIcons.add, color: fg, size: 19),
                  ),
                  if (showLabel) ...<Widget>[
                    const SizedBox(width: 6),
                    Text(
                      LingferStrings.addContent,
                      style: TextStyle(
                        color: fg,
                        fontSize: LingferTokens.fontSizeCaption + 1,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ],
              ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return ConstrainedBox(
      key: anchorKey,
      constraints: const BoxConstraints(
        minWidth: LingferTokens.minTouchTarget,
        minHeight: LingferTokens.minTouchTarget,
      ),
      child: IosPullDownMenuAnchor(
        enabled: !isBusy,
        accessibilityLabel: LingferStrings.addContent,
        sections: buildBookshelfNativeMenuSections(),
        onMenuVisibilityChanged: onMenuVisibilityChanged,
        onSelected: onNativeActionSelected,
        onFallbackTap: onFallbackTap,
        child: Center(child: _pill(context)),
      ),
    );
  }
}
