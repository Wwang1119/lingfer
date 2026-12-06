import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';

/// Rounded card-list bottom drawer replacing legacy `CupertinoActionSheet` (`Phase E`).
class AddContentSheet extends StatefulWidget {
  const AddContentSheet({
    required this.onImportFile,
    required this.onImportCamera,
    required this.onImportPhotos,
    required this.onBrowseCatalog,
    super.key,
  });

  final VoidCallback onImportFile;
  final VoidCallback onImportCamera;
  final VoidCallback onImportPhotos;
  final VoidCallback onBrowseCatalog;

  @override
  State<AddContentSheet> createState() => _AddContentSheetState();
}

class _AddContentSheetState extends State<AddContentSheet> {
  bool _showingOcrSubmenu = false;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final isDark = palette.brightness == Brightness.dark;
    final brandBadgeBg = isDark
        ? LingferTokens.brandTintDark
        : LingferTokens.brandTintLight;

    return LingferBottomSheetShell(
      title: _showingOcrSubmenu
          ? LingferStrings.addOcrCardTitle
          : LingferStrings.addReadingContentTitle,
      maxHeightFactor: 0.68,
      trailing: _showingOcrSubmenu
          ? CupertinoButton(
              padding: EdgeInsets.zero,
              minimumSize: const Size(48, 36),
              onPressed: () => setState(() => _showingOcrSubmenu = false),
              child: Text(
                '‹ 返回',
                style: TextStyle(
                  color: palette.brand,
                  fontSize: LingferTokens.fontSizeCaption,
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          : null,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              LingferStrings.addReadingContentSubtitle,
              style: TextStyle(
                color: palette.inkSecondary,
                fontSize: LingferTokens.fontSizeCaption,
              ),
            ),
            const SizedBox(height: LingferTokens.space16),
            if (!_showingOcrSubmenu) ...<Widget>[
              _AddActionCard(
                icon: CupertinoIcons.doc_text,
                iconBg: brandBadgeBg,
                iconColor: palette.brand,
                title: LingferStrings.addDocCardTitle,
                subtitle: LingferStrings.addDocCardDesc,
                onTap: () {
                  Navigator.of(context).pop();
                  widget.onImportFile();
                },
              ),
              const SizedBox(height: LingferTokens.space12),
              _AddActionCard(
                icon: CupertinoIcons.viewfinder,
                iconBg: LingferTokens.successTint,
                iconColor: palette.success,
                title: LingferStrings.addOcrCardTitle,
                subtitle: LingferStrings.addOcrCardDesc,
                onTap: () => setState(() => _showingOcrSubmenu = true),
              ),
              const SizedBox(height: LingferTokens.space12),
              _AddActionCard(
                icon: CupertinoIcons.book,
                iconBg: LingferTokens.amberTint,
                iconColor: palette.revisit,
                title: LingferStrings.addCatalogCardTitle,
                subtitle: LingferStrings.addCatalogCardDesc,
                onTap: () {
                  Navigator.of(context).pop();
                  widget.onBrowseCatalog();
                },
              ),
            ] else ...<Widget>[
              _AddActionCard(
                icon: CupertinoIcons.camera,
                iconBg: LingferTokens.successTint,
                iconColor: palette.success,
                title: LingferStrings.importFromCamera,
                subtitle: LingferStrings.importFromCameraDesc,
                onTap: () {
                  Navigator.of(context).pop();
                  widget.onImportCamera();
                },
              ),
              const SizedBox(height: LingferTokens.space12),
              _AddActionCard(
                icon: CupertinoIcons.photo_on_rectangle,
                iconBg: brandBadgeBg,
                iconColor: palette.brand,
                title: LingferStrings.importFromPhotos,
                subtitle: LingferStrings.importFromPhotosDesc,
                onTap: () {
                  Navigator.of(context).pop();
                  widget.onImportPhotos();
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _AddActionCard extends StatelessWidget {
  const _AddActionCard({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);

    return LingferSurfaceCard(
      onTap: onTap,
      padding: const EdgeInsets.symmetric(
        horizontal: LingferTokens.space16,
        vertical: 14,
      ),
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 48),
        child: Row(
          children: <Widget>[
            Container(
              width: 44,
              height: 44,
              decoration: BoxDecoration(
                color: iconBg,
                borderRadius: BorderRadius.circular(LingferTokens.space12),
              ),
              child: Icon(icon, color: iconColor, size: 21),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: <Widget>[
                  Text(
                    title,
                    style: TextStyle(
                      color: palette.ink,
                      fontSize: LingferTokens.fontSizeBody - 1,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(height: 3),
                  Text(
                    subtitle,
                    style: TextStyle(
                      color: palette.inkSecondary,
                      fontSize: LingferTokens.fontSizeCaption,
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(width: LingferTokens.space8),
            Icon(
              CupertinoIcons.chevron_right,
              size: 16,
              color: palette.inkSecondary,
            ),
          ],
        ),
      ),
    );
  }
}
