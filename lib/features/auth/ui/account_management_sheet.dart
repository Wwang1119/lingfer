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
import 'account_scope.dart';

part 'account_sheet_rows.dart';

/// Rounded bottom sheet presenting signed-in account identity, explicit Cloud vs Device
/// data boundary explanation, Sign Out, and Apple 5.1.1(v) two-step Account Deletion.
class AccountManagementSheet extends ConsumerStatefulWidget {
  const AccountManagementSheet({this.openedAs, super.key});
  final AccountScope? openedAs;

  @override
  ConsumerState<AccountManagementSheet> createState() =>
      _AccountManagementSheetState();
}

class _AccountManagementSheetState
    extends ConsumerState<AccountManagementSheet> {
  bool _confirmingDelete = false;
  bool _isActing = false;
  String? _errorMessage;

  late final AccountScope? _openedAs;

  @override
  void initState() {
    super.initState();
    _openedAs = widget.openedAs ?? ref.read(accountScopeProvider);
  }

  bool get _current =>
      mounted &&
      ModalRoute.of(context)?.isCurrent == true &&
      _openedAs != null &&
      _openedAs == ref.read(accountScopeProvider);

  void _step(bool confirm) {
    if (!_current || _isActing) return;
    setState(() {
      _confirmingDelete = confirm;
      _errorMessage = null;
    });
  }

  Future<void> _submit({required bool delete}) async {
    if (!_current || _isActing || _confirmingDelete != delete) return;
    setState(() {
      _isActing = true;
      _errorMessage = null;
    });
    try {
      final controller = ref.read(authControllerProvider.notifier);
      if (delete) {
        await controller.deleteAccount();
      } else {
        await controller.signOut();
      }
      if (mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      }
    } catch (error) {
      if (!mounted) return;
      setState(() {
        _isActing = false;
        _errorMessage = error is AuthException
            ? error.userMessage
            : delete
            ? LingferAuthStrings.unavailable
            : LingferAuthStrings.logoutFailed;
      });
    }
  }

  Widget _stale() {
    if (ModalRoute.isCurrentOf(context) == true) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted && ModalRoute.of(context)?.isCurrent == true && !_current) {
          Navigator.of(context).maybePop();
        }
      });
    }
    return const LingferBottomSheetShell(
      child: Text(LingferAuthStrings.changed),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final authState = ref.watch(authControllerProvider);
    final user = authState.user;

    if (user == null ||
        ref.watch(accountScopeProvider) != _openedAs ||
        _openedAs == null) {
      return _stale();
    }

    return PopScope(
      canPop: !_confirmingDelete && !_isActing,
      onPopInvokedWithResult: (popped, result) {
        if (!popped && _confirmingDelete) _step(false);
      },
      child: LingferBottomSheetShell(
        title: _confirmingDelete
            ? LingferStrings.deleteAccountSheetTitle
            : LingferStrings.accountSheetTitle,
        maxHeightFactor: 0.84,
        trailing: _confirmingDelete
            ? CupertinoButton(
                padding: EdgeInsets.zero,
                minimumSize: const Size.square(LingferTokens.minTouchTarget),
                onPressed: _isActing ? null : () => _step(false),
                child: Text(
                  LingferAuthStrings.returnToAccount,
                  style: TextStyle(
                    color: palette.brand,
                    fontSize: LingferTokens.fontSizeCaption,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              )
            : null,
        child: SingleChildScrollView(
          key: ValueKey(_confirmingDelete),
          primary: false,
          child: _confirmingDelete
              ? _buildDeleteConfirmView(palette, user)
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
        _AccountHeader(user: user, brandTint: brandTint),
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
                    ? LingferAuthStrings.cloudWithPilot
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
                    ? LingferAuthStrings.localProfile
                    : LingferStrings.accountDeviceDataDesc,
                palette: palette,
              ),
            ],
          ),
        ),
        const SizedBox(height: LingferTokens.space16),
        if (_errorMessage != null)
          Semantics(
            liveRegion: true,
            child: Text(
              _errorMessage!,
              style: TextStyle(color: palette.danger),
            ),
          ),
        LingferSecondaryButton(
          label: LingferStrings.signOutAction,
          icon: CupertinoIcons.square_arrow_right,
          onPressed: _isActing ? null : () => _submit(delete: false),
        ),
        const SizedBox(height: LingferTokens.space8),
        Text(
          scoped
              ? LingferAuthStrings.profileSignOut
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
          onPressed: _isActing ? null : () => _step(true),
        ),
      ],
    );
  }

  Widget _buildDeleteConfirmView(LingferPalette palette, AuthUser user) {
    final scoped = ref.watch(activeProfileProvider) != null;
    return Column(
      key: const ValueKey<String>('account_delete_confirm'),
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        Semantics(
          header: true,
          child: Text(
            user.maskedEmail,
            style: TextStyle(
              color: palette.ink,
              fontSize: LingferTokens.fontSizeCardTitle,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        const SizedBox(height: LingferTokens.space8),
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
                    ? LingferAuthStrings.eraseWithPilot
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
                title: scoped
                    ? LingferAuthStrings.eraseLocalTitle
                    : LingferStrings.deleteAccountLocalKeptTitle,
                description: scoped
                    ? LingferAuthStrings.eraseLocalNote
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
            label: LingferAuthStrings.exportFirst,
            onPressed: _isActing ? null : () => LearningSheet.show(context),
          ),
        ],
        const SizedBox(height: LingferTokens.space24),
        _DestructiveConfirmButton(
          label: LingferStrings.confirmPermanentDeleteAccount,
          isLoading: _isActing,
          onPressed: _isActing ? null : () => _submit(delete: true),
        ),
        const SizedBox(height: LingferTokens.space12),
        LingferSecondaryButton(
          label: LingferStrings.backToAccountDetail,
          onPressed: _isActing ? null : () => _step(false),
        ),
      ],
    );
  }
}
