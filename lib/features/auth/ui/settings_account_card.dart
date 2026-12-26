import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../learning_sync/domain/learning_scope.dart';
import '../../learning_sync/ui/learning_sheet.dart';
import '../data/auth_api_client.dart';
import '../domain/auth_controller.dart';
import '../domain/auth_models.dart';
import 'account_management_sheet.dart';
import 'account_scope.dart';
import 'email_auth_sheet.dart';

/// Returns true when the Settings account entry should be displayed (`R3`).
/// Hidden when no account service (`AUTH_BASE_URL`) is configured and no local
/// session or status banner exists.
bool isSettingsAccountEntryVisible(WidgetRef ref) {
  final api = ref.watch(authApiClientProvider);
  final auth = ref.watch(authControllerProvider);
  return api.isConfigured || auth.isSignedIn || auth.statusBanner != null;
}

/// Top-of-Settings account row (`R3`):
/// - Unconfigured & signed out -> hidden (`SizedBox.shrink()`)
/// - Signed out -> whole tappable row `邮箱登录 ›`, subtitle `不登录也能阅读和复习`
/// - Signed in -> masked email + `已登录` badge + `›`
class SettingsAccountCard extends ConsumerWidget {
  const SettingsAccountCard({super.key});

  Future<void> _openLoginSheet(BuildContext context, WidgetRef ref) async {
    ref.read(authControllerProvider.notifier).clearBanner();
    final signedIn = await LingferBottomSheetShell.show<bool>(
      context: context,
      useRootNavigator: true,
      builder: (_) => const EmailAuthSheet(),
    );
    if (signedIn == true &&
        context.mounted &&
        ref.read(learningPilotProvider) &&
        ref.read(learningIdentityProvider) != null &&
        ref.read(activeProfileProvider) == null) {
      await LearningSheet.show(context);
    }
  }

  void _openAccountSheet(BuildContext context, WidgetRef ref) {
    ref.read(authControllerProvider.notifier).clearBanner();
    final now = ref.read(accountScopeProvider);
    if (now == null) return;
    LingferBottomSheetShell.show<void>(
      context: context,
      useRootNavigator: true,
      builder: (_) => AccountManagementSheet(openedAs: now),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    if (!isSettingsAccountEntryVisible(ref)) {
      return const SizedBox.shrink();
    }
    final palette = LingferAppTheme.paletteOf(context);
    final authState = ref.watch(authControllerProvider);
    final user = authState.user;
    final isSignedIn = authState.isSignedIn && user != null;

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        _AccountEntrySurface(
          palette: palette,
          user: isSignedIn ? user : null,
          signedInHint: ref.watch(activeProfileProvider) == null
              ? LingferStrings.accountSignedInSubtitle
              : LingferAuthStrings.manage,
          onTap: () => isSignedIn
              ? _openAccountSheet(context, ref)
              : _openLoginSheet(context, ref),
        ),
        if (authState.statusBanner != null) ...<Widget>[
          const SizedBox(height: LingferTokens.space8),
          _AccountStatusBanner(
            message: authState.statusBanner!,
            palette: palette,
            onDismiss: () =>
                ref.read(authControllerProvider.notifier).clearBanner(),
          ),
        ],
      ],
    );
  }
}

class _AccountEntrySurface extends StatelessWidget {
  const _AccountEntrySurface({
    required this.palette,
    required this.user,
    required this.signedInHint,
    required this.onTap,
  });

  final LingferPalette palette;
  final AuthUser? user;
  final String signedInHint;
  final VoidCallback onTap;

  Widget _icon(Color brandTint, bool isSignedIn) => ExcludeSemantics(
    child: Container(
      width: 38,
      height: 38,
      alignment: Alignment.center,
      decoration: BoxDecoration(
        color: brandTint,
        borderRadius: BorderRadius.circular(10),
      ),
      child: isSignedIn
          ? FittedBox(
              fit: BoxFit.scaleDown,
              child: Text(
                user!.monogram,
                style: TextStyle(
                  fontFamily: LingferTokens.bodySerifFamily,
                  color: palette.brand,
                  fontSize: LingferTokens.fontSizeBody + 1,
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          : Icon(CupertinoIcons.envelope, color: palette.brand, size: 19),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final isDark = palette.brightness == Brightness.dark;
    final brandTint = isDark
        ? LingferTokens.brandTintDark
        : LingferTokens.brandTintLight;
    final isSignedIn = user != null;

    return Semantics(
      button: true,
      child: GestureDetector(
        key: const Key('settings_account_entry_row'),
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(
            horizontal: LingferTokens.space16,
            vertical: 14,
          ),
          decoration: BoxDecoration(
            color: palette.surface,
            borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
            border: Border.all(color: palette.divider),
          ),
          child: Row(
            children: <Widget>[
              _icon(brandTint, isSignedIn),
              const SizedBox(width: LingferTokens.space12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Wrap(
                      spacing: LingferTokens.space8,
                      runSpacing: LingferTokens.space4,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: <Widget>[
                        Text(
                          isSignedIn
                              ? user!.maskedEmail
                              : LingferStrings.emailLoginEntryTitle,
                          style: TextStyle(
                            color: palette.ink,
                            fontSize: LingferTokens.fontSizeCardTitle,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        if (isSignedIn) _SignedInPill(palette: palette),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      isSignedIn
                          ? signedInHint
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
              Icon(
                CupertinoIcons.chevron_right,
                key: const Key('settings_account_chevron'),
                size: 16,
                color: palette.inkSecondary,
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SignedInPill extends StatelessWidget {
  const _SignedInPill({required this.palette});

  final LingferPalette palette;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2.5),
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
    );
  }
}

class _AccountStatusBanner extends StatelessWidget {
  const _AccountStatusBanner({
    required this.message,
    required this.palette,
    required this.onDismiss,
  });

  final String message;
  final LingferPalette palette;
  final VoidCallback onDismiss;

  @override
  Widget build(BuildContext context) {
    return Container(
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
              message,
              style: TextStyle(
                color: palette.inkSecondary,
                fontSize: LingferTokens.fontSizeCaption,
              ),
            ),
          ),
          CupertinoButton(
            minimumSize: const Size.square(LingferTokens.minTouchTarget),
            padding: EdgeInsets.zero,
            onPressed: onDismiss,
            child: Icon(
              CupertinoIcons.xmark,
              semanticLabel: LingferAuthStrings.closeNotice,
              size: 14,
              color: palette.inkSecondary,
            ),
          ),
        ],
      ),
    );
  }
}
