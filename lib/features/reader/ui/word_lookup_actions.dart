import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../settings/data/reading_prefs.dart';

/// Compact `[A− | A＋]` font-size stepper for the word lookup card header (`R1`).
class WordLookupFontStepper extends StatelessWidget {
  const WordLookupFontStepper({
    required this.typography,
    required this.onFontSizeChanged,
    super.key,
  });

  final ReaderTypographyScale typography;
  final ValueChanged<double> onFontSizeChanged;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final prev = typography.previousSize;
    final next = typography.nextSize;

    return DecoratedBox(
      decoration: BoxDecoration(
        color: palette.surface,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: palette.divider),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          _FontStepButton(
            buttonKey: const Key('word_lookup_font_decrease'),
            label: 'A−',
            semanticsLabel: LingferStrings.decreaseFontSizeSemantics,
            enabled: prev != null,
            palette: palette,
            onTap: prev != null ? () => onFontSizeChanged(prev) : null,
          ),
          Container(width: 1, height: 16, color: palette.divider),
          _FontStepButton(
            buttonKey: const Key('word_lookup_font_increase'),
            label: 'A＋',
            semanticsLabel: LingferStrings.increaseFontSizeSemantics,
            enabled: next != null,
            palette: palette,
            onTap: next != null ? () => onFontSizeChanged(next) : null,
          ),
        ],
      ),
    );
  }
}

class _FontStepButton extends StatelessWidget {
  const _FontStepButton({
    required this.buttonKey,
    required this.label,
    required this.semanticsLabel,
    required this.enabled,
    required this.palette,
    required this.onTap,
  });

  final Key buttonKey;
  final String label;
  final String semanticsLabel;
  final bool enabled;
  final LingferPalette palette;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      key: buttonKey,
      button: true,
      enabled: enabled,
      label: semanticsLabel,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            minWidth: LingferTokens.minTouchTarget,
            minHeight: LingferTokens.minTouchTarget,
          ),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
            child: Center(
              child: Text(
                label,
                textScaler: TextScaler.noScaling,
                style: TextStyle(
                  color: enabled
                      ? palette.ink
                      : palette.inkSecondary.withValues(alpha: 0.35),
                  fontSize: LingferTokens.fontSizeCaption,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Overflow `Aa` toggle pill used when the lookup card header lacks room for inline `A− / A＋`.
class WordLookupCompactAaButton extends StatelessWidget {
  const WordLookupCompactAaButton({
    required this.expanded,
    required this.onTap,
    super.key,
  });

  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return Semantics(
      key: const Key('word_lookup_aa_toggle'),
      button: true,
      toggled: expanded,
      label: LingferStrings.adjustFontSizeSemantics,
      excludeSemantics: true,
      onTap: onTap,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          constraints: const BoxConstraints(
            minWidth: LingferTokens.minTouchTarget,
            minHeight: LingferTokens.minTouchTarget,
          ),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: expanded
                ? palette.brand.withValues(alpha: 0.12)
                : palette.surface,
            borderRadius: BorderRadius.circular(16),
            border: Border.all(
              color: expanded
                  ? palette.brand.withValues(alpha: 0.4)
                  : palette.divider,
            ),
          ),
          alignment: Alignment.center,
          child: Text(
            'Aa',
            textScaler: TextScaler.noScaling,
            style: TextStyle(
              fontFamily: LingferTokens.bodySerifFamily,
              color: expanded ? palette.brand : palette.ink,
              fontSize: LingferTokens.fontSizeCaption + 1,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ),
    );
  }
}

/// Compact close button keeping dismiss reachable in large font & landscape (`R1`).
class WordLookupCloseButton extends StatelessWidget {
  const WordLookupCloseButton({required this.onClose, super.key});

  final VoidCallback onClose;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return Semantics(
      key: const Key('word_lookup_close'),
      button: true,
      label: LingferStrings.close,
      excludeSemantics: true,
      onTap: onClose,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onClose,
        child: Container(
          width: LingferTokens.minTouchTarget,
          height: LingferTokens.minTouchTarget,
          decoration: BoxDecoration(
            color: palette.surface,
            shape: BoxShape.circle,
            border: Border.all(color: palette.divider),
          ),
          alignment: Alignment.center,
          child: Icon(
            CupertinoIcons.xmark,
            size: 14,
            color: palette.inkSecondary,
          ),
        ),
      ),
    );
  }
}

class LookupCollapsibleToggleRow extends StatelessWidget {
  const LookupCollapsibleToggleRow({
    required this.label,
    required this.expanded,
    required this.onTap,
    super.key,
  });

  final String label;
  final bool expanded;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(
          minHeight: LingferTokens.minTouchTarget,
        ),
        child: Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: <Widget>[
            Flexible(
              child: Text(
                label,
                style: TextStyle(
                  color: palette.inkSecondary,
                  fontSize: LingferTokens.fontSizeCaption,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
            Icon(
              expanded
                  ? CupertinoIcons.chevron_up
                  : CupertinoIcons.chevron_down,
              size: 14,
              color: palette.inkSecondary,
            ),
          ],
        ),
      ),
    );
  }
}

class LookupActionButtons extends StatelessWidget {
  const LookupActionButtons({
    required this.dictFirst,
    required this.isAlreadySaved,
    required this.onSaveVocab,
    required this.onMarkKnown,
    this.saving = false,
    this.onReload,
    this.isKnownWord = false,
    this.isMasteredVocab = false,
    this.onUndoKnown,
    this.canAddAdditionalContext = false,
    this.onTranslateParagraph,
    super.key,
  });

  final bool dictFirst;
  final bool isAlreadySaved;
  final bool saving;
  final VoidCallback? onReload;
  final bool isKnownWord;
  final bool isMasteredVocab;
  final bool canAddAdditionalContext;
  final VoidCallback onSaveVocab;
  final VoidCallback onMarkKnown;
  final VoidCallback? onUndoKnown;
  final VoidCallback? onTranslateParagraph;

  String get _saveLabel {
    if (canAddAdditionalContext) return LingferStrings.saveAdditionalContext;
    return isAlreadySaved
        ? LingferStrings.alreadyInVocab
        : LingferStrings.addToVocab;
  }

  String get _knownLabel {
    if (!isKnownWord) return LingferStrings.markAsKnown;
    return isMasteredVocab
        ? LingferStrings.relearnAction
        : LingferProfileStrings.undoKnownAction;
  }

  VoidCallback get _knownAction =>
      isKnownWord ? (onUndoKnown ?? onMarkKnown) : onMarkKnown;

  bool get _saveDisabled => isAlreadySaved && !canAddAdditionalContext;

  Widget _save(bool secondary) {
    final icon = _saveDisabled
        ? CupertinoIcons.checkmark_alt
        : canAddAdditionalContext
        ? CupertinoIcons.plus_circle_fill
        : CupertinoIcons.bookmark_fill;
    final press = _saveDisabled || saving ? null : onSaveVocab;
    if (secondary) {
      return LingferSecondaryButton(
        label: _saveLabel,
        icon: icon,
        onPressed: press,
      );
    }
    return LingferPrimaryButton(
      label: _saveLabel,
      icon: icon,
      onPressed: press,
    );
  }

  Widget _actions(bool secondary) {
    final save = _save(secondary);
    final known = LingferSecondaryButton(
      key: const Key('word_lookup_known_or_undo_button'),
      label: _knownLabel,
      icon: isKnownWord ? CupertinoIcons.arrow_uturn_left : null,
      onPressed: saving ? null : _knownAction,
    );
    return LayoutBuilder(
      builder: (context, box) {
        final unit = MediaQuery.textScalerOf(
          context,
        ).scale(LingferTokens.fontSizeBody);
        const space = LingferTokens.space12;
        final width =
            unit * (_saveLabel.length + _knownLabel.length + 2) + space * 7;
        if (box.maxWidth < width) {
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              save,
              const SizedBox(height: space),
              known,
            ],
          );
        }
        return Row(
          children: [
            Expanded(flex: secondary ? 2 : 3, child: save),
            const SizedBox(width: space),
            Expanded(flex: 2, child: known),
          ],
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final translate = !dictFirst && onTranslateParagraph != null;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (translate) ...[
          LingferPrimaryButton(
            label: LingferStrings.translateWholeParagraph,
            icon: CupertinoIcons.text_bubble_fill,
            onPressed: saving
                ? null
                : () {
                    Navigator.of(context).pop();
                    onTranslateParagraph!();
                  },
          ),
          const SizedBox(height: LingferTokens.space12),
        ],
        if (saving)
          Semantics(
            liveRegion: true,
            child: const Text(LingferLookupStrings.saving),
          ),
        if (onReload != null)
          LingferSecondaryButton(
            label: LingferLookupStrings.retry,
            onPressed: saving ? null : onReload,
          )
        else
          _actions(translate),
      ],
    );
  }
}
