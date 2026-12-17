import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../../settings/data/reading_prefs.dart';
import '../domain/pdf_continuous_zoom_controller.dart';
import 'pdf_original_zoom_row.dart';

/// "Aa" Typography, Theme, Gloss Density, and Original-PDF Zoom panel (`T2.5`, `T2.6`, & `R1`).
class ReaderTypographySheet extends ConsumerStatefulWidget {
  const ReaderTypographySheet({
    this.isNativePdfView = false,
    this.pdfZoomBridge,
    this.onSwitchToReflow,
    super.key,
  });

  final bool isNativePdfView;
  final PdfViewZoomBridge? pdfZoomBridge;
  final VoidCallback? onSwitchToReflow;

  @override
  ConsumerState<ReaderTypographySheet> createState() =>
      _ReaderTypographySheetState();
}

class _ReaderTypographySheetState extends ConsumerState<ReaderTypographySheet> {
  late final bool _showFirstTimeHint;
  PdfViewZoomBridge? _fallbackZoomBridge;

  PdfViewZoomBridge get _effectiveZoomBridge =>
      widget.pdfZoomBridge ?? (_fallbackZoomBridge ??= PdfViewZoomBridge());

  @override
  void initState() {
    super.initState();
    final alreadyShown = ref.read(readingPrefsProvider).typographyHintShown;
    _showFirstTimeHint = !widget.isNativePdfView && !alreadyShown;
    if (_showFirstTimeHint) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          ref.read(readingPrefsProvider.notifier).markTypographyHintShown();
        }
      });
    }
  }

  @override
  void dispose() {
    _fallbackZoomBridge?.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final prefs = ref.watch(readingPrefsProvider);
    final themeKind = ref.watch(themeKindProvider);
    final mqSize = MediaQuery.sizeOf(context);
    final isLandscape = mqSize.width > mqSize.height && mqSize.height < 500;

    return LingferBottomSheetShell(
      maxHeightFactor: isLandscape
          ? 0.86
          : (widget.isNativePdfView ? 0.58 : 0.48),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            if (widget.isNativePdfView) ...<Widget>[
              PdfOriginalZoomRow(
                zoomBridge: _effectiveZoomBridge,
                palette: palette,
                onSwitchToReflow: widget.onSwitchToReflow != null
                    ? () {
                        Navigator.of(context).pop();
                        widget.onSwitchToReflow!();
                      }
                    : null,
              ),
              const SizedBox(height: LingferTokens.space16),
            ],
            _FontSizeControlSection(
              isNativePdfView: widget.isNativePdfView,
              showFirstTimeHint: _showFirstTimeHint,
              readerFontSize: prefs.readerFontSize,
              palette: palette,
              onSelectFontSize: (size) => ref
                  .read(readingPrefsProvider.notifier)
                  .setReaderFontSize(size),
            ),
            const SizedBox(height: LingferTokens.space16),
            _ThemeAndGlossSection(
              prefs: prefs,
              themeKind: themeKind,
              palette: palette,
              onSelectTheme: (kind) =>
                  ref.read(themeKindProvider.notifier).setTheme(kind),
              onToggleGloss: (enabled) => ref
                  .read(readingPrefsProvider.notifier)
                  .setGlossEnabled(enabled),
              onSelectDensity: (density) => ref
                  .read(readingPrefsProvider.notifier)
                  .setGlossDensity(density),
            ),
          ],
        ),
      ),
    );
  }
}

class _FontSizeControlSection extends StatelessWidget {
  const _FontSizeControlSection({
    required this.isNativePdfView,
    required this.showFirstTimeHint,
    required this.readerFontSize,
    required this.palette,
    required this.onSelectFontSize,
  });

  final bool isNativePdfView;
  final bool showFirstTimeHint;
  final double readerFontSize;
  final LingferPalette palette;
  final ValueChanged<double> onSelectFontSize;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          isNativePdfView
              ? LingferStrings.lookupFontSizeLabel
              : LingferStrings.fontSizeLabel,
          style: TextStyle(
            color: palette.inkSecondary,
            fontSize: LingferTokens.fontSizeCaption,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: LingferTokens.space8),
        LingferEditorialSegmentedBar<double>(
          value: readerFontSize,
          items: <EditorialSegmentItem<double>>[
            for (final size in LingferTokens.readerFontSizes)
              EditorialSegmentItem<double>(
                value: size,
                label: '${size.toInt()}',
              ),
          ],
          onChanged: onSelectFontSize,
        ),
        if (isNativePdfView) ...<Widget>[
          const SizedBox(height: LingferTokens.space8),
          Text(
            LingferStrings.lookupFontSizePdfHint,
            key: const Key('pdf_aa_lookup_font_hint'),
            style: TextStyle(
              color: palette.inkSecondary,
              fontSize: LingferTokens.fontSizeCaption - 1,
            ),
          ),
        ] else if (showFirstTimeHint) ...<Widget>[
          const SizedBox(height: LingferTokens.space8),
          Text(
            LingferStrings.typographyFirstTimeHint,
            key: const Key('reader_typography_first_hint'),
            style: TextStyle(
              color: palette.inkSecondary,
              fontSize: LingferTokens.fontSizeCaption - 1,
            ),
          ),
        ],
      ],
    );
  }
}

class _ThemeAndGlossSection extends StatelessWidget {
  const _ThemeAndGlossSection({
    required this.prefs,
    required this.themeKind,
    required this.palette,
    required this.onSelectTheme,
    required this.onToggleGloss,
    required this.onSelectDensity,
  });

  final ReadingPrefs prefs;
  final LingferThemeKind themeKind;
  final LingferPalette palette;
  final ValueChanged<LingferThemeKind> onSelectTheme;
  final ValueChanged<bool> onToggleGloss;
  final ValueChanged<GlossDensity> onSelectDensity;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          LingferStrings.themeLabel,
          style: TextStyle(
            color: palette.inkSecondary,
            fontSize: LingferTokens.fontSizeCaption,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: LingferTokens.space8),
        LingferEditorialSegmentedBar<LingferThemeKind>(
          value: themeKind,
          items: const <EditorialSegmentItem<LingferThemeKind>>[
            EditorialSegmentItem(
              value: LingferThemeKind.light,
              label: LingferStrings.themeLight,
            ),
            EditorialSegmentItem(
              value: LingferThemeKind.sepia,
              label: LingferStrings.themeSepia,
            ),
            EditorialSegmentItem(
              value: LingferThemeKind.dark,
              label: LingferStrings.themeDark,
            ),
          ],
          onChanged: onSelectTheme,
        ),
        const SizedBox(height: LingferTokens.space16),
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Text(
              LingferStrings.glossToggleLabel,
              style: TextStyle(
                color: palette.ink,
                fontSize: LingferTokens.fontSizeBody,
              ),
            ),
            CupertinoSwitch(
              value: prefs.glossEnabled,
              activeTrackColor: palette.brand,
              onChanged: onToggleGloss,
            ),
          ],
        ),
        if (prefs.glossEnabled) ...<Widget>[
          const SizedBox(height: LingferTokens.space12),
          Text(
            LingferStrings.glossDensityLabel,
            style: TextStyle(
              color: palette.inkSecondary,
              fontSize: LingferTokens.fontSizeCaption,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: LingferTokens.space8),
          LingferEditorialSegmentedBar<GlossDensity>(
            value: prefs.glossDensity,
            items: const <EditorialSegmentItem<GlossDensity>>[
              EditorialSegmentItem(
                value: GlossDensity.low,
                label: LingferStrings.densityLow,
              ),
              EditorialSegmentItem(
                value: GlossDensity.medium,
                label: LingferStrings.densityMedium,
              ),
              EditorialSegmentItem(
                value: GlossDensity.high,
                label: LingferStrings.densityHigh,
              ),
            ],
            onChanged: onSelectDensity,
          ),
        ],
      ],
    );
  }
}
