import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';

import '../../../app/developer_strings.dart';
import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import 'settings_option_controls.dart';

/// A route-local sample that never writes the reader's settings or notebook.
class ComponentPreviewScreen extends StatefulWidget {
  const ComponentPreviewScreen({super.key});

  @override
  State<ComponentPreviewScreen> createState() => _ComponentPreviewScreenState();
}

class _ComponentPreviewScreenState extends State<ComponentPreviewScreen> {
  LingferThemeKind? _preview;
  bool _saved = false;
  bool _known = false;

  @override
  Widget build(BuildContext context) {
    final kind = _preview ?? LingferAppTheme.paletteOf(context).kind;
    return Theme(
      data: LingferAppTheme.buildMaterialTheme(
        kind,
      ).copyWith(platform: Theme.of(context).platform),
      child: Builder(builder: (context) => _screen(context, kind)),
    );
  }

  Widget _screen(BuildContext context, LingferThemeKind kind) {
    final palette = LingferAppTheme.paletteOf(context);
    return Scaffold(
      backgroundColor: palette.background,
      appBar: AppBar(
        backgroundColor: palette.surface,
        foregroundColor: palette.ink,
        elevation: 0,
        title: const Text(
          LingferStrings.debugComponentGallery,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: EdgeInsets.all(LingferTokens.pageHorizontalPadding(context)),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              SettingsAdaptiveOptionBar<LingferThemeKind>(
                value: kind,
                options: const [
                  (LingferThemeKind.light, LingferStrings.themeLight),
                  (LingferThemeKind.sepia, LingferStrings.themeSepia),
                  (LingferThemeKind.dark, LingferStrings.themeDark),
                ],
                onChanged: (value) => setState(() => _preview = value),
              ),
              const SizedBox(height: LingferTokens.space12),
              Text(
                LingferDeveloperStrings.sampleHint,
                style: TextStyle(
                  color: palette.inkSecondary,
                  fontSize: LingferTokens.fontSizeCaption,
                ),
              ),
              const SizedBox(height: LingferTokens.space16),
              _sampleCard(context),
              const SizedBox(height: LingferTokens.space16),
              LingferPrimaryButton(
                key: const Key('gallery_save'),
                label: _saved
                    ? LingferDeveloperStrings.sampleSaved
                    : LingferStrings.addToVocab,
                icon: _saved
                    ? CupertinoIcons.bookmark_fill
                    : CupertinoIcons.bookmark,
                onPressed: () => setState(() => _saved = !_saved),
              ),
              const SizedBox(height: LingferTokens.space12),
              LingferSecondaryButton(
                key: const Key('gallery_known'),
                label: _known
                    ? LingferProfileStrings.undoKnownAction
                    : LingferStrings.markAsKnown,
                icon: _known
                    ? CupertinoIcons.arrow_uturn_left
                    : CupertinoIcons.check_mark_circled,
                onPressed: () => setState(() => _known = !_known),
              ),
              const SizedBox(height: LingferTokens.space12),
              LingferSecondaryButton(
                key: const Key('gallery_dictionary'),
                label: LingferStrings.dictionarySenseLabel,
                onPressed: () => _showSample(context),
              ),
              const SizedBox(height: LingferTokens.space24),
              const Center(
                child: SizedBox(
                  width: 112,
                  child: GeneratedBookCover(
                    title: 'Pride and Prejudice',
                    author: 'Jane Austen',
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _sampleCard(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return LingferSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: LingferTokens.space8,
            runSpacing: LingferTokens.space8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Text(
                LingferDeveloperStrings.sampleWord,
                style: TextStyle(
                  fontFamily: LingferTokens.bodySerifFamily,
                  color: palette.ink,
                  fontSize: LingferTokens.fontSizePageTitle,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const LingferLevelBadge(
                label: LingferStrings.levelGre,
                highlighted: true,
              ),
            ],
          ),
          const SizedBox(height: LingferTokens.space8),
          Text(
            LingferDeveloperStrings.sampleMeaning,
            style: TextStyle(
              color: palette.inkSecondary,
              fontSize: LingferTokens.fontSizeBody,
            ),
          ),
        ],
      ),
    );
  }

  void _showSample(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    LingferBottomSheetShell.show<void>(
      context: context,
      builder: (context) => LingferBottomSheetShell(
        title: LingferDeveloperStrings.sampleWord,
        maxHeightFactor: .86,
        child: SingleChildScrollView(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            mainAxisSize: MainAxisSize.min,
            children: [
              Text(
                LingferDeveloperStrings.sampleMeaning,
                style: TextStyle(
                  color: palette.ink,
                  fontSize: LingferTokens.fontSizeBody,
                ),
              ),
              const SizedBox(height: LingferTokens.space12),
              Text(
                LingferDeveloperStrings.sampleUsage,
                style: TextStyle(
                  fontFamily: LingferTokens.bodySerifFamily,
                  color: palette.ink,
                  fontSize: LingferTokens.defaultReaderFontSize,
                ),
              ),
              const SizedBox(height: LingferTokens.space16),
              LingferSecondaryButton(
                label: LingferStrings.close,
                onPressed: () => Navigator.of(context).maybePop(),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
