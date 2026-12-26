import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../lexicon/data/lexicon_repository.dart';
import '../../lexicon/domain/gloss_selector.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../../reader/ui/glossed_paragraph_text.dart';
import '../../reader/ui/reader_sheets.dart';
import '../../settings/data/reading_prefs.dart';
import '../data/booklist_repository.dart';

/// Runs entirely on the installed excerpt and dictionary. No profile writes.
class CatalogPreview extends StatelessWidget {
  const CatalogPreview({
    required this.item,
    required this.existing,
    required this.hasSample,
    required this.loading,
    required this.status,
    required this.onConfirm,
    required this.onBack,
    required this.onCancel,
    required this.bottom,
    super.key,
  });
  final BooklistItem item;
  final bool existing, hasSample, loading;
  final double bottom;
  final String? status;
  final VoidCallback onBack, onCancel, onConfirm;

  @override
  Widget build(BuildContext context) {
    final p = LingferAppTheme.paletteOf(context);
    final secondary = TextStyle(
      color: p.inkSecondary,
      fontSize: 14,
      height: 1.5,
    );
    final action = loading
        ? LingferSecondaryButton(
            key: ValueKey('booklist_cancel_${item.id}'),
            label: '取消',
            onPressed: onCancel,
          )
        : LingferPrimaryButton(
            key: ValueKey('catalog_add_${item.id}'),
            label: existing
                ? '继续阅读'
                : status != null
                ? '重试'
                : item.isBundled
                ? '加入书架并阅读'
                : '下载并阅读',
            onPressed: onConfirm,
          );
    final actions = Padding(
      padding: EdgeInsets.only(top: 10, bottom: bottom),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          if (status != null || loading)
            Semantics(
              liveRegion: true,
              child: Padding(
                padding: const EdgeInsets.only(bottom: 8),
                child: Text(
                  status ?? (item.isBundled ? '正在加入书架…' : '正在下载并校验…'),
                  style: secondary.copyWith(
                    color: status != null ? p.danger : p.inkSecondary,
                  ),
                ),
              ),
            ),
          action,
        ],
      ),
    );
    return LayoutBuilder(
      builder: (context, box) {
        final pin =
            box.maxHeight - bottom >
            270 * MediaQuery.textScalerOf(context).scale(1);
        final compact =
            box.maxHeight < 370 ||
            MediaQuery.textScalerOf(context).scale(16) > 20;
        final metadata = <Widget>[
          Text(
            item.title,
            style: TextStyle(
              color: p.ink,
              fontFamily: LingferTokens.bodySerifFamily,
              fontSize: 18,
              height: 1.45,
            ),
          ),
          const SizedBox(height: 4),
          Text('${item.author}  ·  ${item.authorZh}', style: secondary),
          if (item.translator != null)
            Text('英译  ${item.translator}', style: secondary),
          Wrap(
            spacing: 12,
            children: [
              Text(item.scope, style: secondary),
              if (item.chapterCount > 1)
                Text('${item.chapterCount} 节', style: secondary),
              Text(item.wordLabel, style: secondary),
              Text(item.language, style: secondary),
            ],
          ),
        ];
        final preview = ListView(
          key: ValueKey('booklist_preview_${item.id}'),
          padding: EdgeInsets.zero,
          children: [
            Align(
              alignment: Alignment.centerLeft,
              child: CupertinoButton(
                padding: EdgeInsets.zero,
                onPressed: onBack,
                child: Text(
                  '‹  返回书目',
                  style: TextStyle(fontSize: 15, color: p.brand),
                ),
              ),
            ),
            Text(
              item.titleZh,
              style: TextStyle(
                color: p.ink,
                fontWeight: FontWeight.w600,
                fontSize: 22,
              ),
            ),
            const SizedBox(height: 4),
            if (!compact) ...metadata,
            if (hasSample && !existing)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text(
                  '旧版选读会保留。能唯一匹配原文的进度、书签和高亮会复制到完整版。',
                  style: secondary.copyWith(color: p.brand),
                ),
              ),
            const SizedBox(height: 14),
            _Excerpt(item: item),
            if (compact) ...[const SizedBox(height: 12), ...metadata],
            const SizedBox(height: 12),
            Text(
              '难度参考  ${item.tierLabel}。按本机词典估算，全文每千词约有 ${item.glossPer1k.round()} 个四级以上、带释义的词次。',
              style: secondary,
            ),
            if (!pin) actions,
          ],
        );
        if (!pin) return preview;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Expanded(child: preview),
            actions,
          ],
        );
      },
    );
  }
}

class _Excerpt extends ConsumerWidget {
  const _Excerpt({required this.item});
  final BooklistItem item;

  void _lookup(BuildContext context, TappedWordContext word) {
    final entry = word.entry;
    final definition = entry == null
        ? ''
        : entry.fullZh.isEmpty
        ? entry.shortZh
        : entry.fullZh;
    showCupertinoDialog<void>(
      context: context,
      builder: (context) => CupertinoAlertDialog(
        title: Text(word.surface),
        content: Text(definition.isEmpty ? '本地词典暂无释义' : definition),
        actions: [
          CupertinoDialogAction(
            onPressed: () => Navigator.pop(context),
            child: const Text('关闭'),
          ),
        ],
      ),
    );
  }

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final p = LingferAppTheme.paletteOf(context);
    final prefs = ref.watch(readingPrefsProvider);
    final lexiconState = ref.watch(lexiconDataSourceProvider);
    final lexicon = lexiconState.asData?.value;
    final known =
        ref.watch(readerKnownLemmasProvider).asData?.value ?? const <String>{};
    final saved =
        ref.watch(readerVocabLemmasProvider).asData?.value ?? const <String>{};
    final boosted =
        ref.watch(readerPersonalBoostLemmasProvider).asData?.value ??
        const <String>{};
    final glosses = lexicon == null
        ? const <WordGloss>[]
        : selectGlosses(
            paragraph: item.preview,
            userLevel: prefs.userLevel,
            density: prefs.glossDensity,
            knownLemmas: known,
            vocabLemmas: saved,
            lexicon: lexicon,
            glossEnabled: prefs.glossEnabled,
            adaptiveEnabled: prefs.adaptiveGlossEnabled,
            personalBoostLemmas: boosted,
          );
    final count = glosses.where((g) => g.kind == GlossKind.regular).length;
    final hint = lexicon == null
        ? lexiconState.hasError
              ? '词典暂不可用'
              : '正在加载词典…'
        : prefs.glossEnabled
        ? '本段 $count 处词注 · 点词可查'
        : '词注已关闭 · 点词可查';
    return LingferSurfaceCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            '开头试读  ·  $hint',
            style: TextStyle(
              fontSize: 13,
              color: p.brand,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 12),
          if (lexicon == null)
            Text(
              item.preview,
              style: TextStyle(
                color: p.ink,
                fontFamily: LingferTokens.bodySerifFamily,
                fontSize: prefs.readerFontSize,
                height: 1.6,
              ),
            )
          else
            GlossedParagraphText(
              paragraphId: 'preview-${item.id}',
              text: item.preview,
              glosses: glosses,
              fontSize: prefs.readerFontSize,
              lineSpacingDelta: prefs.lineSpacingDelta,
              glossEnabled: prefs.glossEnabled,
              lexicon: lexicon,
              onWordTap: (word) => _lookup(context, word),
            ),
        ],
      ),
    );
  }
}
