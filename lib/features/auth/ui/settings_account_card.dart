import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../domain/auth_controller.dart';
import 'account_management_sheet.dart';
import 'email_auth_sheet.dart';

/// Top-of-Settings account card matching Lingfer's tactile card aesthetic across
/// Light, Sepia, and Dark themes.
class SettingsAccountCard extends ConsumerWidget {
  const SettingsAccountCard({super.key});

  void _openLoginSheet(BuildContext context, WidgetRef ref) {
    ref.read(authControllerProvider.notifier).clearBanner();
    LingferBottomSheetShell.show<bool>(
      context: context,
      useRootNavigator: true,
      builder: (_) => const EmailAuthSheet(),
    );
  }

  void _openAccountSheet(BuildContext context, WidgetRef ref) {
    ref.read(authControllerProvider.notifier).clearBanner();
    LingferBottomSheetShell.show<void>(
      context: context,
      useRootNavigator: true,
      builder: (_) => const AccountManagementSheet(),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = LingferAppTheme.paletteOf(context);
    final authState = ref.watch(authControllerProvider);
    final isDark = palette.brightness == Brightness.dark;
    final brandTint =
        isDark ? LingferTokens.brandTintDark : LingferTokens.brandTintLight;
    final brandPill =
        isDark ? LingferTokens.brandPillDark : LingferTokens.brandPillLight;

    final user = authState.user;
    final isSignedIn = authState.isSignedIn && user != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        LingferSurfaceCard(
          onTap: () => isSignedIn
              ? _openAccountSheet(context, ref)
              : _openLoginSheet(context, ref),
          child: Row(
            children: <Widget>[
              Container(
                width: 44,
                height: 44,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: brandTint,
                  borderRadius: BorderRadius.circular(LingferTokens.space12),
                ),
                child: isSignedIn
                    ? Text(
                        user.monogram,
                        style: TextStyle(
                          fontFamily: LingferTokens.bodySerifFamily,
                          color: palette.brand,
                          fontSize: LingferTokens.fontSizePageTitle - 2,
                          fontWeight: FontWeight.w600,
                        ),
                      )
                    : Icon(
                        CupertinoIcons.envelope,
                        color: palette.brand,
                        size: 21,
                      ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Row(
                      children: <Widget>[
                        Flexible(
                          child: Text(
                            isSignedIn
                                ? user.maskedEmail
                                : LingferStrings.emailLoginEntryTitle,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: palette.ink,
                              fontSize: LingferTokens.fontSizeCardTitle,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        if (isSignedIn) ...<Widget>[
                          const SizedBox(width: LingferTokens.space8),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 8,
                              vertical: 2.5,
                            ),
                            decoration: BoxDecoration(
                              color: LingferTokens.successTint,
                              borderRadius: BorderRadius.circular(9),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: <Widget>[
                                Container(
                                  width: 5.5,
                                  height: 5.5,
                                  decoration: BoxDecoration(
                                    color: palette.success,
                                    shape: BoxShape.circle,
                                  ),
                                ),
                                const SizedBox(width: 4),
                                Text(
                                  LingferStrings.accountStatusActive,
                                  style: TextStyle(
                                    color: palette.success,
                                    fontSize: LingferTokens.fontSizeCaption - 2,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      isSignedIn
                          ? LingferStrings.accountSignedInSubtitle
                          : LingferStrings.emailLoginEntrySubtitle,
                      style: TextStyle(
                        color: palette.inkSecondary,
                        fontSize: LingferTokens.fontSizeCaption,
                        height: 1.38,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: LingferTokens.space8),
              if (!isSignedIn)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: LingferTokens.space12,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: brandPill,
                    borderRadius: BorderRadius.circular(16),
                  ),
                  child: Text(
                    LingferStrings.emailLoginAction,
                    style: TextStyle(
                      color: palette.brand,
                      fontSize: LingferTokens.fontSizeCaption,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                )
              else
                Icon(
                  CupertinoIcons.chevron_right,
                  size: 16,
                  color: palette.inkSecondary,
                ),
            ],
          ),
        ),
        if (authState.statusBanner != null) ...<Widget>[
          const SizedBox(height: LingferTokens.space8),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: LingferTokens.space12,
              vertical: LingferTokens.space8,
            ),
            decoration: BoxDecoration(
              color: palette.surface,
              borderRadius: BorderRadius.circular(LingferTokens.space12),
              border: Border.all(color: palette.divider),
            ),
            child: Row(
              children: <Widget>[
                Icon(
                  CupertinoIcons.info_circle,
                  size: 15,
                  color: palette.inkSecondary,
                ),
                const SizedBox(width: LingferTokens.space8),
                Expanded(
                  child: Text(
                    authState.statusBanner!,
                    style: TextStyle(
                      color: palette.inkSecondary,
                      fontSize: LingferTokens.fontSizeCaption,
                    ),
                  ),
                ),
                GestureDetector(
                  behavior: HitTestBehavior.opaque,
                  onTap: () =>
                      ref.read(authControllerProvider.notifier).clearBanner(),
                  child: Padding(
                    padding: const EdgeInsets.all(LingferTokens.space4),
                    child: Icon(
                      CupertinoIcons.xmark,
                      size: 13,
                      color: palette.inkSecondary,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ],
    );
  }
}
