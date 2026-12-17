import 'dart:math' as math;
import 'dart:ui';

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import 'bookshelf_add_button.dart';

export 'bookshelf_add_button.dart'
    show BookshelfAddAction, buildBookshelfNativeMenuSections;

/// Fallback menu presenter for Android (Material bottom menu on phone, spring
/// anchored popover on wide screen) and headless non-UIKit widget tests.
Future<BookshelfAddAction?> showBookshelfAddMenu({
  required BuildContext context,
  required GlobalKey anchorKey,
}) {
  final platform = Theme.of(context).platform;
  final isApple =
      platform == TargetPlatform.iOS || platform == TargetPlatform.macOS;
  final isWide = MediaQuery.sizeOf(context).width >= 600;

  if (isApple || isWide) {
    return showGeneralDialog<BookshelfAddAction>(
      context: context,
      useRootNavigator: true,
      barrierDismissible: true,
      barrierLabel: LingferStrings.close,
      barrierColor: const Color(0x03000000),
      transitionDuration: const Duration(milliseconds: 210),
      pageBuilder: (dialogCtx, _, _) => _AnchoredBookshelfAddPopover(
        anchorKey: anchorKey,
        onSelected: (action) => Navigator.of(dialogCtx).pop(action),
      ),
      transitionBuilder: (ctx, animation, _, child) {
        if (MediaQuery.disableAnimationsOf(ctx)) return child;
        final fade = CurvedAnimation(parent: animation, curve: Curves.easeOutCubic, reverseCurve: Curves.easeInCubic);
        final scale = Tween<double>(begin: 0.86, end: 1.0).animate(
          CurvedAnimation(parent: animation, curve: Curves.easeOutBack, reverseCurve: Curves.easeInCubic),
        );
        return FadeTransition(
          opacity: fade,
          child: ScaleTransition(scale: scale, alignment: Alignment.topRight, child: child),
        );
      },
    );
  }

  return showModalBottomSheet<BookshelfAddAction>(
    context: context,
    useRootNavigator: true,
    isScrollControlled: true,
    backgroundColor: Colors.transparent,
    barrierColor: LingferTokens.typographySheetScrim,
    builder: (sheetCtx) => _MaterialBookshelfBottomMenu(
      onSelected: (action) => Navigator.of(sheetCtx).pop(action),
    ),
  );
}

class _AnchoredBookshelfAddPopover extends StatelessWidget {
  const _AnchoredBookshelfAddPopover({
    required this.anchorKey,
    required this.onSelected,
  });

  final GlobalKey anchorKey;
  final ValueChanged<BookshelfAddAction> onSelected;

  Rect? _resolveAnchorRect() {
    final ctx = anchorKey.currentContext;
    if (ctx == null || !ctx.mounted) return null;
    final renderObj = ctx.findRenderObject();
    if (renderObj is! RenderBox || !renderObj.hasSize) return null;
    return renderObj.localToGlobal(Offset.zero) & renderObj.size;
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final safePad = MediaQuery.paddingOf(context);
    final isDark = palette.brightness == Brightness.dark;
    final useSolidFallback = MediaQuery.highContrastOf(context) ||
        MediaQuery.accessibleNavigationOf(context) ||
        MediaQuery.disableAnimationsOf(context);

    return LayoutBuilder(
      builder: (context, constraints) {
        final screenW = constraints.maxWidth;
        final screenH = constraints.maxHeight;
        final anchor = _resolveAnchorRect();
        final menuWidth = math.min(
          244.0,
          math.max(196.0, screenW - LingferTokens.space32),
        );
        final minLeft = safePad.left + LingferTokens.space16;
        final maxLeft = math.max(
          minLeft,
          screenW - safePad.right - LingferTokens.space16 - menuWidth,
        );
        final desiredLeft = anchor != null ? anchor.right - menuWidth : maxLeft;
        final left = desiredLeft.clamp(minLeft, maxLeft);

        final minTop = safePad.top + LingferTokens.space8;
        final maxMenuHeight =
            math.max(160.0, screenH - safePad.top - safePad.bottom - 32.0);
        final desiredTop =
            anchor != null ? anchor.bottom + LingferTokens.space8 : minTop + 52;
        final top = math.min(
          math.max(minTop, desiredTop),
          math.max(minTop, screenH - safePad.bottom - 236.0),
        );

        final decorated = Container(
          key: const Key('p1_anchored_add_menu'),
          width: menuWidth,
          decoration: BoxDecoration(
            color: useSolidFallback
                ? palette.surface
                : palette.surface.withValues(alpha: isDark ? 0.86 : 0.88),
            borderRadius: BorderRadius.circular(15),
            border: Border.all(
              color: useSolidFallback
                  ? palette.inkSecondary.withValues(alpha: 0.45)
                  : (isDark
                      ? LingferTokens.darkSubtleBorder
                      : palette.divider),
            ),
            boxShadow: <BoxShadow>[
              BoxShadow(
                color: isDark
                    ? LingferTokens.darkCardShadow
                    : LingferTokens.navShadowLight,
                blurRadius: 28,
                offset: const Offset(0, 12),
              ),
            ],
          ),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              maxWidth: menuWidth,
              maxHeight: maxMenuHeight,
            ),
            child: SingleChildScrollView(
              child: _SingleDispatchAddMenuList(
                palette: palette,
                isPopover: true,
                onSelected: onSelected,
              ),
            ),
          ),
        );

        return Material(
          type: MaterialType.transparency,
          child: Stack(
            children: <Widget>[
              Positioned(
                left: left,
                top: top,
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(15),
                  child: useSolidFallback
                      ? decorated
                      : BackdropFilter(
                          filter: ImageFilter.blur(sigmaX: 24, sigmaY: 24),
                          child: decorated,
                        ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _MaterialBookshelfBottomMenu extends StatelessWidget {
  const _MaterialBookshelfBottomMenu({required this.onSelected});

  final ValueChanged<BookshelfAddAction> onSelected;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final isFoldInner = MediaQuery.sizeOf(context).width >= 520;

    return Align(
      alignment: Alignment.bottomCenter,
      heightFactor: 1.0,
      child: ConstrainedBox(
        constraints: BoxConstraints(
          maxWidth: isFoldInner ? 440 : double.infinity,
        ),
        child: Container(
          key: const Key('p1_material_bottom_add_menu'),
          margin: isFoldInner
              ? const EdgeInsets.only(bottom: LingferTokens.space16)
              : EdgeInsets.zero,
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: isFoldInner
                ? BorderRadius.circular(LingferTokens.sheetRadius)
                : const BorderRadius.vertical(
                    top: Radius.circular(LingferTokens.sheetRadius),
                  ),
            border: Border.all(color: palette.divider),
          ),
          child: SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: LingferTokens.space12),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: <Widget>[
                    Container(
                      width: 36,
                      height: 4,
                      decoration: BoxDecoration(color: LingferTokens.grabberColor, borderRadius: BorderRadius.circular(2)),
                    ),
                    const SizedBox(height: LingferTokens.space8),
                    _SingleDispatchAddMenuList(palette: palette, isPopover: false, onSelected: onSelected),
                  ],
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

class _SingleDispatchAddMenuList extends StatefulWidget {
  const _SingleDispatchAddMenuList({
    required this.palette,
    required this.isPopover,
    required this.onSelected,
  });

  final LingferPalette palette;
  final bool isPopover;
  final ValueChanged<BookshelfAddAction> onSelected;

  @override
  State<_SingleDispatchAddMenuList> createState() =>
      _SingleDispatchAddMenuListState();
}

class _SingleDispatchAddMenuListState
    extends State<_SingleDispatchAddMenuList> {
  bool _dispatched = false;

  void _trigger(BookshelfAddAction action) {
    if (_dispatched) return;
    _dispatched = true;
    HapticFeedback.selectionClick();
    widget.onSelected(action);
  }

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final rowDivider = Container(
      height: 0.7,
      margin: EdgeInsets.only(left: widget.isPopover ? 16 : 52),
      color: p.divider,
    );

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _AddMenuActionRow(
          key: const Key('p1_action_import_file'),
          label: LingferStrings.p1ImportFile,
          icon: CupertinoIcons.doc_text,
          palette: p,
          isPopover: widget.isPopover,
          onTap: () => _trigger(BookshelfAddAction.importFile),
        ),
        rowDivider,
        _AddMenuActionRow(
          key: const Key('p1_action_camera_ocr'),
          label: LingferStrings.p1CameraOcr,
          icon: CupertinoIcons.camera,
          palette: p,
          isPopover: widget.isPopover,
          onTap: () => _trigger(BookshelfAddAction.cameraOcr),
        ),
        rowDivider,
        _AddMenuActionRow(
          key: const Key('p1_action_pick_photos'),
          label: LingferStrings.p1PickPhotos,
          icon: CupertinoIcons.photo_on_rectangle,
          palette: p,
          isPopover: widget.isPopover,
          onTap: () => _trigger(BookshelfAddAction.pickPhotos),
        ),
        Container(
          key: const Key('p1_catalog_section_divider'),
          height: 6,
          color: p.divider.withValues(alpha: 0.55),
        ),
        _AddMenuActionRow(
          key: const Key('p1_action_curated_books'),
          label: LingferStrings.p1CuratedBooks,
          icon: CupertinoIcons.book,
          palette: p,
          isPopover: widget.isPopover,
          onTap: () => _trigger(BookshelfAddAction.browseCatalog),
        ),
      ],
    );
  }
}

class _AddMenuActionRow extends StatefulWidget {
  const _AddMenuActionRow({
    required this.label,
    required this.icon,
    required this.palette,
    required this.isPopover,
    required this.onTap,
    super.key,
  });

  final String label;
  final IconData icon;
  final LingferPalette palette;
  final bool isPopover;
  final VoidCallback onTap;

  @override
  State<_AddMenuActionRow> createState() => _AddMenuActionRowState();
}

class _AddMenuActionRowState extends State<_AddMenuActionRow> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final p = widget.palette;
    final pressBg = p.brightness == Brightness.dark
        ? LingferTokens.brandTintDark
        : LingferTokens.brandTintLight;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapCancel: () => setState(() => _pressed = false),
      onTapUp: (_) => setState(() => _pressed = false),
      onTap: widget.onTap,
      child: Container(
        color: _pressed ? pressBg : const Color(0x00000000),
        constraints: const BoxConstraints(minHeight: LingferTokens.minTouchTarget),
        padding: EdgeInsets.symmetric(
          horizontal: widget.isPopover ? LingferTokens.space16 : LingferTokens.space24,
          vertical: LingferTokens.space12,
        ),
        child: Row(
          children: <Widget>[
            if (!widget.isPopover) ...<Widget>[
              Icon(widget.icon, size: 20, color: p.brand),
              const SizedBox(width: LingferTokens.space16),
            ],
            Expanded(
              child: Text(
                widget.label,
                style: TextStyle(
                  color: p.ink,
                  fontSize: LingferTokens.fontSizeBody - 1,
                  fontWeight: FontWeight.w500,
                ),
              ),
            ),
            if (widget.isPopover) ...<Widget>[
              const SizedBox(width: LingferTokens.space12),
              Icon(widget.icon, size: 19, color: p.ink),
            ],
          ],
        ),
      ),
    );
  }
}
