import 'package:flutter/cupertino.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';

class OnboardingFrame extends StatelessWidget {
  const OnboardingFrame({
    required this.step,
    required this.exitLabel,
    required this.onExit,
    required this.onBack,
    required this.child,
    super.key,
  });
  final int step;
  final String exitLabel;
  final VoidCallback? onExit, onBack;
  final Widget child;

  Widget _navigation(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return Row(
      children: [
        if (step == 0) ...[
          Icon(CupertinoIcons.book_fill, color: palette.brand),
          const SizedBox(width: LingferTokens.space8),
          Expanded(
            child: Text(
              LingferStrings.appName,
              style: TextStyle(
                color: palette.brand,
                fontSize: LingferTokens.fontSizeBody,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ] else ...[
          CupertinoButton(
            key: const Key('onboarding_back'),
            padding: EdgeInsets.zero,
            onPressed: onBack,
            child: Icon(
              CupertinoIcons.chevron_back,
              color: palette.ink,
              semanticLabel: LingferWelcomeStrings.back,
            ),
          ),
          Expanded(
            child: Align(
              alignment: Alignment.centerLeft,
              child: Semantics(
                label: LingferWelcomeStrings.progress(step),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (var i = 0; i < 3; i++)
                      Container(
                        margin: const EdgeInsets.only(
                          right: LingferTokens.space4,
                        ),
                        height: LingferTokens.space4,
                        width: LingferTokens.space16,
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(
                            LingferTokens.space4,
                          ),
                          color: i < step ? palette.brand : palette.divider,
                        ),
                      ),
                  ],
                ),
              ),
            ),
          ),
        ],
        CupertinoButton(
          key: const Key('onboarding_exit'),
          padding: EdgeInsets.zero,
          onPressed: onExit,
          child: Text(
            exitLabel,
            style: TextStyle(
              color: palette.brand,
              fontSize: LingferTokens.fontSizeCaption,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    return SafeArea(
      child: Center(
        child: ConstrainedBox(
          constraints: const BoxConstraints(
            maxWidth: LingferTokens.tabletPageMaxWidth,
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: LingferTokens.pageHorizontalPadding(context),
              vertical: LingferTokens.space8,
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                _navigation(context),
                const SizedBox(height: LingferTokens.space8),
                Expanded(child: child),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class OnboardingHeading extends StatelessWidget {
  const OnboardingHeading(this.title, this.subtitle, {super.key});
  final String title, subtitle;
  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Semantics(
          header: true,
          child: Text(
            title,
            style: LingferTokens.sheetTitleStyle(palette, title).copyWith(
              fontSize: LingferTokens.fontSizePageTitle + LingferTokens.space4,
              height: 1.3,
            ),
          ),
        ),
        const SizedBox(height: LingferTokens.space8),
        Text(
          subtitle,
          style: TextStyle(
            color: palette.inkSecondary,
            fontSize: LingferTokens.fontSizeCaption + 1,
            height: 1.5,
          ),
        ),
        const SizedBox(height: LingferTokens.space16),
      ],
    );
  }
}
