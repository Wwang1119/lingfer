part of 'account_management_sheet.dart';

class _AccountHeader extends StatelessWidget {
  const _AccountHeader({required this.user, required this.brandTint});
  final AuthUser user;
  final Color brandTint;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return LingferSurfaceCard(
      child: Row(
        children: <Widget>[
          ExcludeSemantics(
            child: Container(
              width: 48,
              height: 48,
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: brandTint,
                borderRadius: BorderRadius.circular(14),
              ),
              child: FittedBox(
                fit: BoxFit.scaleDown,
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
                textAlign: TextAlign.center,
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
