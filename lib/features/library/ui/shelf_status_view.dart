import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/books_stream.dart';

class ShelfStatusView extends ConsumerWidget {
  const ShelfStatusView({this.notices, this.loading = false, super.key});
  final Widget? notices;
  final bool loading;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = LingferAppTheme.paletteOf(context);
    return ListView(
      padding: EdgeInsets.only(
        bottom: LingferTokens.floatingNavClearance(context),
      ),
      children: [
        ?notices,
        if (loading)
          const Padding(
            padding: EdgeInsets.all(LingferTokens.space16),
            child: CupertinoActivityIndicator(),
          )
        else
          LingferSurfaceCard(
            child: Column(
              children: [
                Semantics(
                  liveRegion: true,
                  child: Text(
                    LingferShelfStrings.loadFailed,
                    style: TextStyle(color: palette.ink, height: 1.45),
                  ),
                ),
                const SizedBox(height: LingferTokens.space12),
                LingferSecondaryButton(
                  label: LingferShelfStrings.retryShelf,
                  onPressed: () => ref.invalidate(booksStreamProvider),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
