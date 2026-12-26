import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../shared/widgets/primary_button.dart';
import 'strings.dart';
import 'theme/app_theme.dart';
import 'theme/tokens.dart';

enum LaunchFailure { storage, preferences }

/// A short, accessible launch and retry surface. It is independent of the
/// account, database and preferences providers so failed startup can retry.
class LaunchSurface extends StatelessWidget {
  const LaunchSurface({this.failure, this.onRetry, super.key});
  final LaunchFailure? failure;
  final VoidCallback? onRetry;

  Widget _content(LingferPalette palette, bool compact) {
    final status = failure;
    final title = switch (status) {
      null => LaunchStrings.opening,
      LaunchFailure.storage => LaunchStrings.storage,
      LaunchFailure.preferences => LaunchStrings.preferences,
    };
    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        if (!compact) ...[
          Icon(
            CupertinoIcons.book,
            color: palette.brand,
            size: LingferTokens.minTouchTarget,
          ),
          const SizedBox(height: LingferTokens.space16),
        ],
        Semantics(
          header: true,
          liveRegion: true,
          child: Text(
            title,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: palette.ink,
              fontSize: LingferTokens.fontSizePageTitle,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        SizedBox(
          height: compact ? LingferTokens.space8 : LingferTokens.space16,
        ),
        if (status == null)
          Center(child: CupertinoActivityIndicator(color: palette.inkSecondary))
        else ...[
          Text(
            status == LaunchFailure.storage
                ? LaunchStrings.recovery
                : LaunchStrings.preferencesRecovery,
            textAlign: TextAlign.center,
            style: TextStyle(
              color: palette.inkSecondary,
              fontSize: LingferTokens.fontSizeBody,
              height: 1.55,
            ),
          ),
          SizedBox(
            height: compact ? LingferTokens.space12 : LingferTokens.space24,
          ),
          Align(
            child: ConstrainedBox(
              constraints: const BoxConstraints(
                maxWidth: LingferTokens.sheetMaxWidth,
              ),
              child: LingferPrimaryButton(
                key: const Key('launch_retry'),
                label: LingferStrings.retry,
                onPressed: onRetry,
              ),
            ),
          ),
        ],
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final kind = MediaQuery.platformBrightnessOf(context) == Brightness.dark
        ? LingferThemeKind.dark
        : LingferThemeKind.light;
    final palette = LingferPalette.of(kind);
    final compact = MediaQuery.sizeOf(context).height < 460;
    return AnnotatedRegion<SystemUiOverlayStyle>(
      value: LingferAppTheme.systemOverlayStyleFor(kind),
      child: MaterialApp(
        debugShowCheckedModeBanner: false,
        theme: LingferAppTheme.buildMaterialTheme(kind),
        title: LingferStrings.appFullTitle,
        home: Scaffold(
          backgroundColor: palette.background,
          body: SafeArea(
            child: Center(
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxWidth: compact
                      ? LingferTokens.tabletPageMaxWidth
                      : LingferTokens.sheetMaxWidth,
                ),
                child: SingleChildScrollView(
                  padding: EdgeInsets.symmetric(
                    horizontal: LingferTokens.space24,
                    vertical: compact
                        ? LingferTokens.space8
                        : LingferTokens.space24,
                  ),
                  child: _content(palette, compact),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
