import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../settings/data/reading_prefs.dart';
import 'reader_body_style.dart';

class ReaderLayoutPreview extends StatelessWidget {
  const ReaderLayoutPreview({
    required this.text,
    required this.prefs,
    required this.horizontal,
    this.onPagingChanged,
    super.key,
  });
  final String text;
  final ReadingPrefs prefs;
  final bool horizontal;
  final ValueChanged<bool>? onPagingChanged;

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
            color: palette.background,
            border: Border.all(color: palette.divider),
          ),
          child: Padding(
            padding: EdgeInsets.symmetric(
              horizontal: prefs.readerMargin,
              vertical: 10,
            ),
            child: Text(
              text,
              key: const Key('reader_layout_preview'),
              maxLines: 2,
              overflow: TextOverflow.ellipsis,
              style: readerBodyStyle(
                context,
                fontSize: prefs.readerFontSize,
                glossed: false,
                lineSpacingDelta: prefs.lineSpacingDelta,
              ).copyWith(color: palette.ink),
            ),
          ),
        ),
        if (onPagingChanged != null) ...[
          const SizedBox(height: LingferTokens.space12),
          Semantics(
            label: '本书阅读方式',
            child: LingferEditorialSegmentedBar<bool>(
              key: const Key('reader_paging_style'),
              value: horizontal,
              items: const [
                EditorialSegmentItem(value: false, label: '上下滚动'),
                EditorialSegmentItem(value: true, label: '左右翻页'),
              ],
              onChanged: (value) {
                Navigator.of(context).pop();
                onPagingChanged!(value);
              },
            ),
          ),
        ],
        const SizedBox(height: LingferTokens.space16),
      ],
    );
  }
}

class ReaderLayoutSettings extends ConsumerWidget {
  const ReaderLayoutSettings({required this.prefs, super.key});
  final ReadingPrefs prefs;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(readingPrefsProvider.notifier);
    final palette = LingferAppTheme.paletteOf(context);
    final label = TextStyle(
      color: palette.inkSecondary,
      fontSize: LingferTokens.fontSizeCaption,
      fontWeight: FontWeight.w600,
    );
    Widget control(
      String title,
      int value,
      List<String> names,
      ValueChanged<int> changed,
    ) => Row(
      children: [
        Text(title, style: label),
        const SizedBox(width: LingferTokens.space12),
        Expanded(
          child: LingferEditorialSegmentedBar<int>(
            value: value,
            items: [
              for (var i = -1; i <= 1; i++)
                EditorialSegmentItem(value: i, label: names[i + 1]),
            ],
            onChanged: changed,
          ),
        ),
      ],
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        control('行距', prefs.spacingStep, const [
          '紧凑',
          '适中',
          '舒展',
        ], (step) => notifier.setPageLayout(spacing: step)),
        const SizedBox(height: LingferTokens.space12),
        control('页边', prefs.marginStep, const [
          '窄',
          '标准',
          '宽',
        ], (step) => notifier.setPageLayout(margin: step)),
        Align(
          alignment: Alignment.centerRight,
          child: CupertinoButton(
            key: const Key('reset_reader_layout'),
            padding: EdgeInsets.zero,
            onPressed: () => notifier.setPageLayout(reset: true),
            child: Text('恢复默认排版', style: label.copyWith(color: palette.brand)),
          ),
        ),
      ],
    );
  }
}
