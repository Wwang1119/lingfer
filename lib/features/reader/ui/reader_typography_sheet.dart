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
import 'reader_layout_settings.dart';

/// "Aa" Typography, Theme, Gloss Density, and Original-PDF Zoom panel (`T2.5`, `T2.6`, & `R1`).
class ReaderTypographySheet extends ConsumerStatefulWidget {
  const ReaderTypographySheet({
    this.isNativePdfView = false,
    this.pdfZoomBridge,
    this.onSwitchToReflow,
    this.horizontalPaging = false,
    this.onPagingChanged,
    this.preview = '',
    super.key,
  });

  final bool isNativePdfView;
  final PdfViewZoomBridge? pdfZoomBridge;
  final VoidCallback? onSwitchToReflow;
  final bool horizontalPaging;
  final ValueChanged<bool>? onPagingChanged;
  final String preview;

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

  Widget _themeChooser(LingferPalette palette) {
    final themeKind = ref.watch(themeKindProvider);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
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
          onChanged: (kind) =>
              ref.read(themeKindProvider.notifier).setTheme(kind),
        ),

        const SizedBox(height: LingferTokens.space16),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final prefs = ref.watch(readingPrefsProvider);
    final mqSize = MediaQuery.sizeOf(context);
    final isLandscape = mqSize.width > mqSize.height && mqSize.height < 500;

    final themes = _themeChooser(palette);
    return LingferBottomSheetShell(
      maxHeightFactor: isLandscape
          ? 0.86
          : (widget.isNativePdfView
                ? 0.58
                : widget.preview.isEmpty
                ? 0.48
                : .76),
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
            if (isLandscape) themes,
            if (!widget.isNativePdfView && widget.preview.isNotEmpty)
              ReaderLayoutPreview(
                text: widget.preview,
                prefs: prefs,
                onPagingChanged: widget.onPagingChanged,
                horizontal: widget.horizontalPaging,
              ),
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
            if (!widget.isNativePdfView && widget.preview.isNotEmpty)
              ReaderLayoutSettings(prefs: prefs),
            if (!isLandscape) themes,
            _GlossSection(
              prefs: prefs,
              palette: palette,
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

class _GlossSection extends StatelessWidget {
  const _GlossSection({
    required this.prefs,
    required this.palette,
    required this.onToggleGloss,
    required this.onSelectDensity,
  });

  final ReadingPrefs prefs;
  final LingferPalette palette;
  final ValueChanged<bool> onToggleGloss;
  final ValueChanged<GlossDensity> onSelectDensity;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Expanded(
              child: Text(
                LingferStrings.glossToggleLabel,
                style: TextStyle(
                  color: palette.ink,
                  fontSize: LingferTokens.fontSizeBody,
                ),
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
