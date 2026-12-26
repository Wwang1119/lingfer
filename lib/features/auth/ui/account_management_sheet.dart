import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../learning_sync/domain/learning_scope.dart';
import '../../learning_sync/ui/learning_sheet.dart';
import '../domain/auth_controller.dart';
import '../domain/auth_models.dart';

/// Rounded bottom sheet presenting signed-in account identity, explicit Cloud vs Device
/// data boundary explanation, Sign Out, and Apple 5.1.1(v) two-step Account Deletion.
class AccountManagementSheet extends ConsumerStatefulWidget {
  const AccountManagementSheet({super.key});

  @override
  ConsumerState<AccountManagementSheet> createState() =>
      _AccountManagementSheetState();
}

class _AccountManagementSheetState
    extends ConsumerState<AccountManagementSheet> {
  bool _confirmingDelete = false;
  bool _isActing = false;
  String? _errorMessage;

  Future<void> _handleSignOut() async {
    if (_isActing) return;
    setState(() {
      _isActing = true;
      _errorMessage = null;
    });
    await ref.read(authControllerProvider.notifier).signOut();
    if (mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _handleDeleteAccount() async {
    if (_isActing) return;
    setState(() {
      _isActing = true;
      _errorMessage = null;
    });
    try {
      await ref.read(authControllerProvider.notifier).deleteAccount();
      if (mounted) {
        Navigator.of(context).pop();
      }
    } on AuthException catch (err) {
      if (!mounted) return;
      setState(() {
        _isActing = false;
        _errorMessage = err.userMessage;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _isActing = false;
        _errorMessage = '无法连接账号服务，请检查网络后重试';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final authState = ref.watch(authControllerProvider);
    final user = authState.user;

    if (user == null) {
      return const SizedBox.shrink();
    }

    return LingferBottomSheetShell(
      title: _confirmingDelete
          ? LingferStrings.deleteAccountSheetTitle
          : LingferStrings.accountSheetTitle,
      maxHeightFactor: 0.84,
      trailing: _confirmingDelete
          ? CupertinoButton(
              padding: EdgeInsets.zero,
              minimumSize: const Size(48, 36),
              onPressed: _isActing
                  ? null
                  : () => setState(() {
                      _confirmingDelete = false;
                      _errorMessage = null;
                    }),
              child: Text(
                '‹ 返回',
                style: TextStyle(
                  color: palette.brand,
                  fontSize: LingferTokens.fontSizeCaption,
                  fontWeight: FontWeight.w600,
                ),
              ),
            )
          : null,
      child: SingleChildScrollView(
        child: AnimatedSwitcher(
          duration: LingferTokens.animationDuration,
          switchInCurve: LingferTokens.animationCurve,
          child: _confirmingDelete
              ? _buildDeleteConfirmView(palette)
              : _buildOverview(palette, user),
        ),
      ),
    );
  }

  Widget _buildOverview(LingferPalette palette, AuthUser user) {
    final pilot = ref.watch(learningPilotProvider);
    final scoped = ref.watch(activeProfileProvider) != null;
    final isDark = palette.brightness == Brightness.dark;
    final brandTint = isDark
        ? LingferTokens.brandTintDark
        : LingferTokens.brandTintLight;

    return Column(
      key: const ValueKey<String>('account_overview'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        LingferSurfaceCard(
          child: Row(
            children: <Widget>[
              Container(
                width: 48,
                height: 48,
                alignment: Alignment.center,
                decoration: BoxDecoration(
                  color: brandTint,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Text(
                  user.monogram,
                  style: TextStyle(
                    fontFamily: LingferTokens.bodySerifFamily,
                    color: palette.brand,
                    fontSize: LingferTokens.fontSizePageTitle - 1,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: <Widget>[
                    Text(
                      user.maskedEmail,
                      style: TextStyle(
                        color: palette.ink,
                        fontSize: LingferTokens.fontSizeCardTitle,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(height: LingferTokens.space4),
                    const _AccountActiveBadge(),
                  ],
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: LingferTokens.space12),
        LingferSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                LingferStrings.accountDataBoundaryTitle,
                style: TextStyle(
                  color: palette.ink,
                  fontSize: LingferTokens.fontSizeCaption + 1,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: LingferTokens.space12),
              _DataBoundaryRow(
                icon: CupertinoIcons.cloud,
                iconBg: brandTint,
                iconColor: palette.brand,
                title: LingferStrings.accountCloudDataTitle,
                description: pilot
                    ? '登录使用邮箱与会话。只有另行开启同步，才会保存所选学习记录。'
                    : LingferStrings.accountCloudDataDesc,
                palette: palette,
              ),
              const SizedBox(height: LingferTokens.space12),
              Container(height: 1, color: palette.divider),
              const SizedBox(height: LingferTokens.space12),
              _DataBoundaryRow(
                icon: CupertinoIcons.book,
                iconBg: LingferTokens.successTint,
                iconColor: palette.success,
                title: LingferStrings.accountDeviceDataTitle,
                description: scoped
                    ? '原书保存在本机账号书架。可以在学习同步中导出学习记录、暂停同步或删除云端副本。'
                    : LingferStrings.accountDeviceDataDesc,
                palette: palette,
              ),
            ],
          ),
        ),
        const SizedBox(height: LingferTokens.space16),
        LingferSecondaryButton(
          label: LingferStrings.signOutAction,
          icon: CupertinoIcons.square_arrow_right,
          onPressed: _isActing ? null : _handleSignOut,
        ),
        const SizedBox(height: LingferTokens.space8),
        Text(
          scoped
              ? '退出会停止同步并返回游客书架。未上传的修改保留在本机账号内，用同一账号登录后可再次确认同步。'
              : LingferStrings.signOutHint,
          textAlign: TextAlign.center,
          style: TextStyle(
            color: palette.inkSecondary,
            fontSize: LingferTokens.fontSizeCaption - 1,
          ),
        ),
        const SizedBox(height: LingferTokens.space12),
        LingferSecondaryButton(
          label: LingferStrings.deleteAccountAction,
          icon: CupertinoIcons.trash,
          isDestructive: true,
          onPressed: _isActing
              ? null
              : () => setState(() {
                  _confirmingDelete = true;
                  _errorMessage = null;
                }),
        ),
      ],
    );
  }

  Widget _buildDeleteConfirmView(LingferPalette palette) {
    final scoped = ref.watch(activeProfileProvider) != null;
    return Column(
      key: const ValueKey<String>('account_delete_confirm'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Text(
          LingferStrings.deleteAccountWarningIntro,
          style: TextStyle(
            color: palette.inkSecondary,
            fontSize: LingferTokens.fontSizeCaption,
            height: 1.5,
          ),
        ),
        const SizedBox(height: LingferTokens.space16),
        LingferSurfaceCard(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              _DataBoundaryRow(
                icon: CupertinoIcons.trash,
                iconBg: LingferTokens.dangerTint,
                iconColor: palette.danger,
                title: LingferStrings.deleteAccountCloudImpactTitle,
                description: ref.watch(learningPilotProvider)
                    ? '服务端会清除邮箱绑定和所有云端学习记录，撤销全部会话。重新注册无法恢复原账号。'
                    : LingferStrings.deleteAccountCloudImpactDesc,
                palette: palette,
                titleColor: palette.danger,
              ),
              const SizedBox(height: LingferTokens.space12),
              Container(height: 1, color: palette.divider),
              const SizedBox(height: LingferTokens.space12),
              _DataBoundaryRow(
                icon: CupertinoIcons.checkmark_shield,
                iconBg: LingferTokens.successTint,
                iconColor: palette.success,
                title: LingferStrings.deleteAccountLocalKeptTitle,
                description: scoped
                    ? '游客资料不变。当前账号的本机书架将被隔离，注销后无法再打开。请先导出需要保留的记录，并确认已另存原书。'
                    : LingferStrings.deleteAccountLocalKeptDesc,
                palette: palette,
              ),
            ],
          ),
        ),
        if (_errorMessage != null) ...<Widget>[
          const SizedBox(height: LingferTokens.space12),
          Container(
            padding: const EdgeInsets.symmetric(
              horizontal: LingferTokens.space12,
              vertical: 10,
            ),
            decoration: BoxDecoration(
              color: LingferTokens.dangerTint,
              borderRadius: BorderRadius.circular(LingferTokens.space12),
            ),
            child: Text(
              _errorMessage!,
              style: TextStyle(
                color: palette.danger,
                fontSize: LingferTokens.fontSizeCaption,
              ),
            ),
          ),
        ],
        if (scoped) ...[
          const SizedBox(height: 12),
          LingferSecondaryButton(
            label: '先查看或导出学习记录',
            onPressed: _isActing ? null : () => LearningSheet.show(context),
          ),
        ],
        const SizedBox(height: LingferTokens.space24),
        _DestructiveConfirmButton(
          label: LingferStrings.confirmPermanentDeleteAccount,
          isLoading: _isActing,
          onPressed: _isActing ? null : _handleDeleteAccount,
        ),
        const SizedBox(height: LingferTokens.space12),
        LingferSecondaryButton(
          label: LingferStrings.backToAccountDetail,
          onPressed: _isActing
              ? null
              : () => setState(() {
                  _confirmingDelete = false;
                  _errorMessage = null;
                }),
        ),
      ],
    );
  }
}

class _AccountActiveBadge extends StatelessWidget {
  const _AccountActiveBadge();

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 3),
      decoration: BoxDecoration(
        color: LingferTokens.successTint,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: <Widget>[
          Container(
            width: 6,
            height: 6,
            decoration: BoxDecoration(
              color: palette.success,
              shape: BoxShape.circle,
            ),
          ),
          const SizedBox(width: 5),
          Text(
            LingferStrings.accountStatusActive,
            style: TextStyle(
              color: palette.success,
              fontSize: LingferTokens.fontSizeCaption - 1,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

class _DataBoundaryRow extends StatelessWidget {
  const _DataBoundaryRow({
    required this.icon,
    required this.iconBg,
    required this.iconColor,
    required this.title,
    required this.description,
    required this.palette,
    this.titleColor,
  });

  final IconData icon;
  final Color iconBg;
  final Color iconColor;
  final String title;
  final String description;
  final LingferPalette palette;
  final Color? titleColor;

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Container(
          width: 34,
          height: 34,
          decoration: BoxDecoration(
            color: iconBg,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Icon(icon, size: 17, color: iconColor),
        ),
        const SizedBox(width: LingferTokens.space12),
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: <Widget>[
              Text(
                title,
                style: TextStyle(
                  color: titleColor ?? palette.ink,
                  fontSize: LingferTokens.fontSizeCaption + 1,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(height: 3),
              Text(
                description,
                style: TextStyle(
                  color: palette.inkSecondary,
                  fontSize: LingferTokens.fontSizeCaption,
                  height: 1.42,
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _DestructiveConfirmButton extends StatelessWidget {
  const _DestructiveConfirmButton({
    required this.label,
    required this.onPressed,
    this.isLoading = false,
  });

  final String label;
  final VoidCallback? onPressed;
  final bool isLoading;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final enabled = onPressed != null && !isLoading;

    return ConstrainedBox(
      constraints: const BoxConstraints(
        minHeight: LingferTokens.primaryButtonHeight,
      ),
      child: CupertinoButton(
        padding: const EdgeInsets.symmetric(
          horizontal: LingferTokens.space16,
          vertical: LingferTokens.space12,
        ),
        color: palette.danger,
        disabledColor: palette.danger.withValues(alpha: 0.45),
        borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
        onPressed: enabled ? onPressed : null,
        child: Row(
          mainAxisAlignment: MainAxisAlignment.center,
          children: <Widget>[
            if (isLoading) ...<Widget>[
              const CupertinoActivityIndicator(color: LingferTokens.coverInk),
              const SizedBox(width: LingferTokens.space8),
            ],
            Flexible(
              child: Text(
                label,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: LingferTokens.coverInk,
                  fontSize: LingferTokens.fontSizeBody,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
