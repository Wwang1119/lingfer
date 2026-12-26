import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';

const Key kEmailAuthOtpInputKey = ValueKey<String>('lingfer_email_otp_input');

/// Accept a single unambiguous six-digit run in a pasted message. Concatenating
/// unrelated date or expiration digits would consume an attempt on a wrong code.
class _SixDigitsExtractorFormatter extends TextInputFormatter {
  _SixDigitsExtractorFormatter(this.onRejected);
  final VoidCallback onRejected;
  static final _code = RegExp(
    r'(?:^|[^0-9])([0-9]{3}[ \u00a0]?[0-9]{3})(?![0-9])',
  );
  static final _partial = RegExp(r'^[0-9]{0,6}$');

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final text = newValue.text.replaceAllMapped(
      RegExp('[０-９]'),
      (m) => String.fromCharCode(m[0]!.codeUnitAt(0) - 0xfee0),
    );
    if (_partial.hasMatch(text)) return newValue.copyWith(text: text);
    var source = text;
    final previous = oldValue.text;
    final selection = oldValue.selection;
    if (selection.isValid && selection.end <= previous.length) {
      final before = previous.substring(0, selection.start);
      final after = previous.substring(selection.end);
      if (text.startsWith(before) &&
          text.endsWith(after) &&
          text.length - before.length - after.length >= 6) {
        source = text.substring(before.length, text.length - after.length);
      }
    }
    final candidates = _code.allMatches(source).take(2).toList();
    if (candidates.length != 1) {
      onRejected();
      return oldValue;
    }
    final digits = candidates.single[1]!.replaceAll(RegExp('[^0-9]'), '');
    return TextEditingValue(
      text: digits,
      selection: const TextSelection.collapsed(offset: 6),
    );
  }
}

/// Editorial 6-cell verification code input supporting system one-time-code autofill,
/// clipboard paste extraction, keyboard focus, and widget test `enterText`.
class SixDigitOtpField extends StatefulWidget {
  const SixDigitOtpField({
    required this.controller,
    required this.focusNode,
    required this.onChanged,
    this.onCompleted,
    this.enabled = true,
    this.hasError = false,
    super.key,
  });

  final TextEditingController controller;
  final FocusNode focusNode;
  final ValueChanged<String> onChanged;
  final ValueChanged<String>? onCompleted;
  final bool enabled;
  final bool hasError;

  @override
  State<SixDigitOtpField> createState() => _SixDigitOtpFieldState();
}

class _SixDigitOtpFieldState extends State<SixDigitOtpField> {
  String _lastCompleted = '';
  bool _ambiguous = false;

  void _rejectPaste() {
    if (mounted && !_ambiguous) setState(() => _ambiguous = true);
  }

  @override
  void initState() {
    super.initState();
    widget.focusNode.addListener(_onFocusChange);
    widget.controller.addListener(_onControllerChange);
  }

  @override
  void didUpdateWidget(covariant SixDigitOtpField oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.focusNode != widget.focusNode) {
      oldWidget.focusNode.removeListener(_onFocusChange);
      widget.focusNode.addListener(_onFocusChange);
    }
    if (oldWidget.controller != widget.controller) {
      oldWidget.controller.removeListener(_onControllerChange);
      widget.controller.addListener(_onControllerChange);
    }
    if (widget.controller.text.length < 6) {
      _lastCompleted = '';
    }
  }

  @override
  void dispose() {
    widget.focusNode.removeListener(_onFocusChange);
    widget.controller.removeListener(_onControllerChange);
    super.dispose();
  }

  void _onFocusChange() {
    if (mounted) setState(() {});
  }

  void _onControllerChange() {
    if (widget.controller.text.isEmpty) {
      _ambiguous = false;
      _lastCompleted = '';
    }
    if (mounted) setState(() {});
  }

  void _handleTextChanged(String raw) {
    if (_ambiguous) setState(() => _ambiguous = false);
    if (raw.length < 6) {
      _lastCompleted = '';
    }
    widget.onChanged(raw);
    if (raw.length == 6 && raw != _lastCompleted) {
      _lastCompleted = raw;
      widget.focusNode.unfocus();
      widget.onCompleted?.call(raw);
    }
  }

  Widget _digits(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final isDark = palette.brightness == Brightness.dark;
    final digits = widget.controller.text;
    final hasFocus = widget.focusNode.hasFocus;
    final activeIndex = digits.length.clamp(0, 5);
    return Row(
      children: List<Widget>.generate(6, (index) {
        final hasChar = index < digits.length;
        final char = hasChar ? digits[index] : '';
        final isActiveSlot =
            hasFocus &&
            widget.enabled &&
            (index == activeIndex || (digits.length == 6 && index == 5));

        final (borderColor, borderWidth) = _border(
          palette,
          active: isActiveSlot,
          filled: hasChar,
        );
        final fillColor = widget.hasError
            ? LingferTokens.dangerTint
            : palette.surface;

        return Expanded(
          child: Padding(
            padding: EdgeInsets.only(
              left: index == 0 ? 0 : LingferTokens.space4,
              right: index == 5 ? 0 : LingferTokens.space4,
            ),
            child: AnimatedContainer(
              duration: MediaQuery.disableAnimationsOf(context)
                  ? Duration.zero
                  : const Duration(milliseconds: 160),
              curve: LingferTokens.animationCurve,
              height: MediaQuery.textScalerOf(
                context,
              ).scale(36).clamp(54.0, 80.0),
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: fillColor,
                borderRadius: BorderRadius.circular(LingferTokens.space12),
                border: Border.all(color: borderColor, width: borderWidth),
                boxShadow: isActiveSlot && !widget.hasError
                    ? <BoxShadow>[
                        BoxShadow(
                          color: isDark
                              ? LingferTokens.brandTintDark
                              : LingferTokens.brandTintLight,
                          blurRadius: 10,
                          spreadRadius: 1,
                        ),
                      ]
                    : const <BoxShadow>[],
              ),
              child: hasChar
                  ? FittedBox(
                      fit: BoxFit.scaleDown,
                      child: Text(
                        char,
                        style: TextStyle(
                          fontFamily: LingferTokens.bodySerifFamily,
                          color: palette.ink,
                          fontSize: LingferTokens.fontSizePageTitle,
                          fontWeight: FontWeight.w600,
                          fontFeatures: const <FontFeature>[
                            FontFeature.tabularFigures(),
                          ],
                        ),
                      ),
                    )
                  : (isActiveSlot
                        ? Container(
                            width: 1.8,
                            height: 20,
                            decoration: BoxDecoration(
                              color: palette.brand,
                              borderRadius: BorderRadius.circular(2),
                            ),
                          )
                        : const SizedBox.shrink()),
            ),
          ),
        );
      }),
    );
  }

  (Color, double) _border(
    LingferPalette p, {
    required bool active,
    required bool filled,
  }) {
    if (widget.hasError) return (p.danger, 1.4);
    if (active) return (p.brand, 1.6);
    return filled ? (p.brand.withValues(alpha: .38), 1.2) : (p.divider, 1.0);
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.enabled
              ? () => FocusScope.of(context).requestFocus(widget.focusNode)
              : null,
          child: Stack(
            alignment: Alignment.center,
            children: <Widget>[
              ExcludeSemantics(child: _digits(context)),
              Positioned.fill(
                child: Opacity(
                  opacity: 0,
                  alwaysIncludeSemantics: true,
                  child: TextField(
                    key: kEmailAuthOtpInputKey,
                    controller: widget.controller,
                    focusNode: widget.focusNode,
                    enabled: widget.enabled,
                    keyboardType: TextInputType.number,
                    textInputAction: TextInputAction.done,
                    autofillHints: const <String>[AutofillHints.oneTimeCode],
                    autocorrect: false,
                    enableSuggestions: false,
                    showCursor: false,
                    inputFormatters: <TextInputFormatter>[
                      _SixDigitsExtractorFormatter(_rejectPaste),
                    ],
                    decoration: const InputDecoration(
                      labelText: LingferAuthStrings.enterCode,
                      border: InputBorder.none,
                      counterText: '',
                    ),
                    onChanged: _handleTextChanged,
                  ),
                ),
              ),
            ],
          ),
        ),
        if (_ambiguous)
          Semantics(
            liveRegion: true,
            child: Text(
              LingferAuthStrings.ambiguous,
              style: TextStyle(
                color: palette.danger,
                fontSize: LingferTokens.fontSizeCaption,
              ),
            ),
          ),
      ],
    );
  }
}
