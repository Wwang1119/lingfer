import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';

/// Bookshelf tab screen (skeleton in Stage 1, full bookshelf in Stage 2).
class LibraryScreen extends StatelessWidget {
  const LibraryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return Scaffold(
      backgroundColor: palette.background,
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(LingferTokens.space24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                LingferStrings.tabLibrary,
                style: TextStyle(
                  color: palette.ink,
                  fontSize: LingferTokens.fontSizeLargeTitle,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: LingferTokens.space24),
              LingferSurfaceCard(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Icon(
                          CupertinoIcons.book,
                          color: palette.brand,
                          size: LingferTokens.fontSizePageTitle,
                        ),
                        const SizedBox(width: LingferTokens.space8),
                        Text(
                          LingferStrings.emptyLibraryTitle,
                          style: TextStyle(
                            color: palette.ink,
                            fontSize: LingferTokens.fontSizeCardTitle,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: LingferTokens.space8),
                    Text(
                      LingferStrings.emptyLibrarySubtitle,
                      style: TextStyle(
                        color: palette.inkSecondary,
                        fontSize: LingferTokens.fontSizeCaption,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
