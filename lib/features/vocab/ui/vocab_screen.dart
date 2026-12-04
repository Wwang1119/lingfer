import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';

/// Vocabulary notebook tab screen (skeleton in Stage 1, full notebook in Stage 3).
class VocabScreen extends StatelessWidget {
  const VocabScreen({super.key});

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
                LingferStrings.tabVocab,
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
                          CupertinoIcons.bookmark,
                          color: palette.brand,
                          size: LingferTokens.fontSizePageTitle,
                        ),
                        const SizedBox(width: LingferTokens.space8),
                        Text(
                          LingferStrings.noVocabTitle,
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
                      LingferStrings.noVocabSubtitle,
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
