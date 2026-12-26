import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../learning_sync/domain/learning_scope.dart';
import '../data/scan_recovery.dart';

class ScanRecoveryNotice extends ConsumerWidget {
  const ScanRecoveryNotice({
    required this.busy,
    required this.onReview,
    super.key,
  });
  final bool busy;
  final ValueChanged<RecoveredPhotos> onReview;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final item = ref.watch(recoveredPhotosProvider).asData?.value;
    if (item == null || !item.belongsTo(ref.watch(activeProfileProvider))) {
      return const SizedBox.shrink();
    }
    final palette = LingferAppTheme.paletteOf(context);
    final count = item.paths.length;
    void discard() {
      final inbox = ref.read(scanRecoveryProvider);
      if (inbox?.consume(item, ref.read(activeProfileProvider)) == true) {
        ref.invalidate(recoveredPhotosProvider);
      }
    }

    return Padding(
      padding: const EdgeInsets.only(bottom: LingferTokens.space12),
      child: LingferSurfaceCard(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                count == 0
                    ? LingferShelfStrings.lostSelection
                    : LingferShelfStrings.recoveredNote(
                        count,
                        item.missing,
                        append: item.append,
                      ),
                style: TextStyle(
                  color: palette.ink,
                  fontSize: LingferTokens.fontSizeBody,
                  height: 1.45,
                ),
              ),
            ),
            const SizedBox(height: LingferTokens.space8),
            Wrap(
              alignment: WrapAlignment.spaceBetween,
              spacing: 12,
              children: [
                if (count > 0)
                  CupertinoButton(
                    padding: EdgeInsets.zero,
                    minimumSize: const Size.square(48),
                    onPressed: busy ? null : () => onReview(item),
                    child: Text(
                      LingferShelfStrings.recoveredPreview,
                      style: TextStyle(color: palette.brand),
                    ),
                  ),
                CupertinoButton(
                  padding: EdgeInsets.zero,
                  minimumSize: const Size.square(48),
                  onPressed: busy ? null : discard,
                  child: Text(
                    count == 0
                        ? LingferShelfStrings.gotIt
                        : LingferShelfStrings.skipRecovered,
                    style: TextStyle(color: palette.inkSecondary),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}
