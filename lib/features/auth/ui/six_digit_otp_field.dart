import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';

const Key kEmailAuthOtpInputKey = ValueKey<String>('lingfer_email_otp_input');

/// Extracts up to 6 digits even when the user pastes an entire verification message.
class _SixDigitsExtractorFormatter extends TextInputFormatter {
  const _SixDigitsExtractorFormatter();

  @override
  TextEditingValue formatEditUpdate(
    TextEditingValue oldValue,
    TextEditingValue newValue,
  ) {
    final digitsOnly = newValue.text.replaceAll(RegExp(r'[^0-9]'), '');
    final clamped =
        digitsOnly.length > 6 ? digitsOnly.substring(0, 6) : digitsOnly;
    return TextEditingValue(
      text: clamped,
      selection: TextSelection.collapsed(offset: clamped.length),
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
    if (mounted) setState(() {});
  }

  void _handleTextChanged(String raw) {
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

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final isDark = palette.brightness == Brightness.dark;
    final digits = widget.controller.text;
    final hasFocus = widget.focusNode.hasFocus;
    final activeIndex = digits.length.clamp(0, 5);

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: widget.enabled
          ? () => FocusScope.of(context).requestFocus(widget.focusNode)
          : null,
      child: Stack(
        alignment: Alignment.center,
        children: <Widget>[
          Row(
            children: List<Widget>.generate(6, (index) {
              final hasChar = index < digits.length;
              final char = hasChar ? digits[index] : '';
              final isActiveSlot = hasFocus &&
                  widget.enabled &&
                  (index == activeIndex || (digits.length == 6 && index == 5));

              final Color borderColor;
              final double borderWidth;
              if (widget.hasError) {
                borderColor = palette.danger;
                borderWidth = 1.4;
              } else if (isActiveSlot) {
                borderColor = palette.brand;
                borderWidth = 1.6;
              } else if (hasChar) {
                borderColor = palette.brand.withValues(alpha: 0.38);
                borderWidth = 1.2;
              } else {
                borderColor = palette.divider;
                borderWidth = 1.0;
              }

              final Color fillColor = widget.hasError
                  ? LingferTokens.dangerTint
                  : palette.surface;

              return Expanded(
                child: Padding(
                  padding: EdgeInsets.only(
                    left: index == 0 ? 0 : LingferTokens.space4,
                    right: index == 5 ? 0 : LingferTokens.space4,
                  ),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 160),
                    curve: LingferTokens.animationCurve,
                    height: 54,
                    alignment: Alignment.center,
                    decoration: BoxDecoration(
                      color: fillColor,
                      borderRadius:
                          BorderRadius.circular(LingferTokens.space12),
                      border: Border.all(
                        color: borderColor,
                        width: borderWidth,
                      ),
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
                        ? Text(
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
          ),
          Positioned.fill(
            child: Opacity(
              opacity: 0.01,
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
                inputFormatters: const <TextInputFormatter>[
                  _SixDigitsExtractorFormatter(),
                ],
                decoration: const InputDecoration(
                  border: InputBorder.none,
                  counterText: '',
                ),
                onChanged: _handleTextChanged,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
