import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import 'vocab_actions.dart';

/// Common layout for saved and standalone known words. A long lemma or a
/// larger type size moves the source/action below the definition.
class VocabTileSummary extends StatelessWidget {
  const VocabTileSummary({
    required this.lemma,
    required this.sense,
    required this.known,
    required this.trailing,
    this.provenance,
    this.excerpt,
    super.key,
  });
  final String lemma;
  final String sense;
  final bool known;
  final Widget trailing;
  final String? provenance;
  final String? excerpt;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final accent = known ? palette.success : palette.revisit;
    final font = MediaQuery.textScalerOf(
      context,
    ).scale(LingferTokens.fontSizeCardTitle + .5);
    return Row(
      children: [
        Container(
          width: 3,
          height: 36,
          decoration: BoxDecoration(
            color: accent.withValues(alpha: .75),
            borderRadius: BorderRadius.circular(2),
          ),
        ),
        const SizedBox(width: 12),
        Expanded(
          child: LayoutBuilder(
            builder: (context, bounds) {
              final stack =
                  excerpt != null ||
                  bounds.maxWidth <
                      120 +
                          font * (lemma.characters.length * .55).clamp(7, 15) ||
                  (provenance != null && bounds.maxWidth < 360);
              final main = _content(palette, stack);
              if (stack) {
                return Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    main,
                    const SizedBox(height: 8),
                    Align(
                      alignment: known
                          ? Alignment.centerRight
                          : Alignment.centerLeft,
                      child: trailing,
                    ),
                  ],
                );
              }
              return Row(
                children: [
                  Expanded(child: main),
                  const SizedBox(width: 8),
                  ConstrainedBox(
                    constraints: BoxConstraints(
                      maxWidth: bounds.maxWidth * .43,
                    ),
                    child: trailing,
                  ),
                ],
              );
            },
          ),
        ),
      ],
    );
  }

  Widget _content(LingferPalette palette, bool stack) => Column(
    crossAxisAlignment: CrossAxisAlignment.start,
    mainAxisSize: MainAxisSize.min,
    children: [
      Wrap(
        spacing: 6,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text(
            lemma,
            maxLines: stack ? 2 : 1,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              fontFamily: LingferTokens.bodySerifFamily,
              fontFamilyFallback: LingferTokens.mixedTextFallback,
              color: palette.ink,
              fontSize: LingferTokens.fontSizeCardTitle + .5,
              fontWeight: FontWeight.w600,
            ),
          ),
          if (provenance != null) _badge(palette),
        ],
      ),
      if (sense.trim().isNotEmpty) ...[
        const SizedBox(height: 3),
        Text(
          sense,
          maxLines: stack ? 2 : 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            color: palette.inkSecondary,
            fontSize: LingferTokens.fontSizeCaption,
          ),
        ),
      ],
      if (excerpt != null) ...[
        const SizedBox(height: LingferTokens.space8),
        Text(
          excerpt!,
          maxLines: 3,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: LingferTokens.bodySerifFamily,
            fontFamilyFallback: LingferTokens.mixedTextFallback,
            color: palette.ink,
            fontSize: LingferTokens.fontSizeCaption,
            height: 1.44,
          ),
        ),
      ],
    ],
  );

  Widget _badge(LingferPalette palette) => Container(
    padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
    decoration: BoxDecoration(
      color: known ? palette.background : palette.brand.withValues(alpha: .1),
      borderRadius: BorderRadius.circular(6),
    ),
    child: Text(
      provenance!,
      style: TextStyle(
        color: known ? palette.inkSecondary : palette.brand,
        fontSize: 10.5,
        fontWeight: FontWeight.w600,
      ),
    ),
  );
}

class VocabTileAction extends StatefulWidget {
  const VocabTileAction({
    required this.label,
    required this.onPressed,
    super.key,
  });
  final String label;
  final Future<void> Function() onPressed;

  @override
  State<VocabTileAction> createState() => _VocabTileActionState();
}

class _VocabTileActionState extends State<VocabTileAction> {
  bool _busy = false;
  Future<void> _apply() async {
    if (_busy) return;
    HapticFeedback.selectionClick();
    setState(() => _busy = true);
    await applyVocabChange(context, widget.onPressed);
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return CupertinoButton(
      padding: EdgeInsets.zero,
      minimumSize: const Size(48, 48),
      onPressed: _busy ? null : _apply,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
        decoration: BoxDecoration(
          color: LingferTokens.segmentedTrackColor(palette),
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: palette.divider, width: .75),
        ),
        child: Text(
          widget.label,
          style: TextStyle(
            color: palette.brand,
            fontSize: LingferTokens.fontSizeCaption - 1,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );
  }
}
