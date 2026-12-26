import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/vocab_dao.dart';
import '../../../shared/widgets/widgets.dart';
import '../../lexicon/data/lexicon_repository.dart';
import '../data/vocab_service.dart';
import '../domain/review_quiz_engine.dart';
import 'vocab_source_and_edit_sheets.dart';

/// Individual saved context card inside [VocabDetailSheet] (`L1.2` & `L1.4`).
class VocabContextCard extends ConsumerWidget {
  const VocabContextCard({
    required this.item,
    required this.contextRow,
    required this.totalContexts,
    required this.onCloseDetailSheet,
    super.key,
  });

  final VocabWithSource item;
  final VocabContext contextRow;
  final int totalContexts;
  final VoidCallback onCloseDetailSheet;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final palette = LingferAppTheme.paletteOf(context);
    final bookTitle = item.titleForContext(contextRow);
    final senseText = contextRow.contextSense.trim().isNotEmpty
        ? contextRow.contextSense.trim()
        : item.entry.dictSense.split('\n').first.trim();
    final span = locateTargetWordSpan(
      sentence: contextRow.sentence,
      surface: contextRow.surface,
      lemma: item.entry.lemma,
    );

    return Container(
      key: ValueKey<String>('vocab_context_card_${contextRow.id}'),
      padding: const EdgeInsets.all(LingferTokens.space12),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
        border: Border.all(
          color: contextRow.isPrimary && totalContexts > 1
              ? palette.brand.withValues(alpha: 0.45)
              : palette.divider,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          Wrap(
            spacing: 8,
            runSpacing: 6,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: <Widget>[
              if (contextRow.isPrimary)
                LingferLevelBadge(
                  label: LingferStrings.primaryContextBadge,
                  highlighted: totalContexts > 1,
                )
              else
                GestureDetector(
                  key: ValueKey<String>('set_primary_ctx_${contextRow.id}'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => ref
                      .read(vocabServiceProvider)
                      .setPrimaryContext(
                        vocabId: item.entry.id,
                        contextId: contextRow.id,
                      ),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: palette.surface,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(color: palette.divider),
                    ),
                    child: Text(
                      LingferStrings.setAsPrimaryContext,
                      style: TextStyle(
                        color: palette.brand,
                        fontSize: LingferTokens.fontSizeCaption - 2,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ),
              VocabSenseSourcePill(senseSource: contextRow.senseSource),
              Text(
                '${LingferStrings.reviewSurfaceFormLabel}：${contextRow.surface}',
                style: TextStyle(
                  fontFamily: LingferTokens.bodySerifFamily,
                  color: palette.inkSecondary,
                  fontSize: LingferTokens.fontSizeCaption - 1,
                ),
              ),
            ],
          ),
          if (senseText.isNotEmpty) ...<Widget>[
            const SizedBox(height: LingferTokens.space8),
            Text(
              senseText,
              style: TextStyle(
                color: palette.ink,
                fontSize: LingferTokens.fontSizeBody,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (contextRow.sentence.trim().isNotEmpty) ...<Widget>[
            const SizedBox(height: LingferTokens.space8),
            _buildHighlightedSentence(palette, contextRow.sentence, span),
          ],
          const SizedBox(height: 10),
          Row(
            children: <Widget>[
              Expanded(
                child: GestureDetector(
                  key: ValueKey<String>('jump_ctx_source_${contextRow.id}'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => navigateToVerifiedVocabSource(
                    context: context,
                    ref: ref,
                    entry: item.entry,
                    targetContext: contextRow,
                    fallbackTitle: bookTitle,
                    onBeforePushReader: onCloseDetailSheet,
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: <Widget>[
                      Icon(CupertinoIcons.book, size: 14, color: palette.brand),
                      const SizedBox(width: 4),
                      Flexible(
                        child: Text(
                          '$bookTitle · ${LingferStrings.jumpToSource}',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(
                            color: palette.brand,
                            fontSize: LingferTokens.fontSizeCaption - 1,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              CupertinoButton(
                key: ValueKey<String>('edit_ctx_${contextRow.id}'),
                padding: const EdgeInsets.symmetric(horizontal: 6),
                minimumSize: const Size(36, 28),
                onPressed: () => LingferBottomSheetShell.show<bool>(
                  context: context,
                  builder: (_) => VocabContextEditSheet(
                    entry: item.entry,
                    targetContext: contextRow,
                  ),
                ),
                child: Text(
                  '编辑',
                  style: TextStyle(
                    color: palette.inkSecondary,
                    fontSize: LingferTokens.fontSizeCaption - 1,
                  ),
                ),
              ),
              CupertinoButton(
                key: ValueKey<String>('delete_ctx_${contextRow.id}'),
                padding: const EdgeInsets.only(left: 4),
                minimumSize: const Size(36, 28),
                onPressed: () => ref
                    .read(vocabServiceProvider)
                    .deleteSingleContext(
                      vocabId: item.entry.id,
                      contextId: contextRow.id,
                    ),
                child: Text(
                  LingferStrings.deleteSingleContext,
                  style: TextStyle(
                    color: palette.danger,
                    fontSize: LingferTokens.fontSizeCaption - 1,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildHighlightedSentence(
    LingferPalette palette,
    String sentence,
    (int, int)? span,
  ) {
    final style = TextStyle(
      fontFamily: LingferTokens.bodySerifFamily,
      color: palette.ink,
      fontSize: LingferTokens.fontSizeBody - 1,
      height: 1.5,
    );
    if (span == null) return Text(sentence, style: style);
    return RichText(
      text: TextSpan(
        style: style,
        children: <InlineSpan>[
          if (span.$1 > 0) TextSpan(text: sentence.substring(0, span.$1)),
          TextSpan(
            text: sentence.substring(span.$1, span.$2),
            style: style.copyWith(
              color: palette.brand,
              fontWeight: FontWeight.w700,
            ),
          ),
          if (span.$2 < sentence.length)
            TextSpan(text: sentence.substring(span.$2)),
        ],
      ),
    );
  }
}

/// Sheet allowing the reader to revise surface form / lemma, contextual sense
/// (`VocabSenseSource.user`), or sentence (repairing missing or two-column text).
class VocabContextEditSheet extends ConsumerStatefulWidget {
  const VocabContextEditSheet({
    required this.entry,
    this.targetContext,
    super.key,
  });

  final VocabEntry entry;
  final VocabContext? targetContext;

  @override
  ConsumerState<VocabContextEditSheet> createState() =>
      _VocabContextEditSheetState();
}

class _VocabContextEditSheetState extends ConsumerState<VocabContextEditSheet> {
  late final TextEditingController _wordCtrl;
  late final TextEditingController _senseCtrl;
  late final TextEditingController _sentenceCtrl;
  bool _saving = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final ctx = widget.targetContext;
    _wordCtrl = TextEditingController(
      text: ctx?.surface ?? widget.entry.surface,
    );
    _senseCtrl = TextEditingController(
      text: ctx?.contextSense ?? widget.entry.contextSense,
    );
    _sentenceCtrl = TextEditingController(
      text: ctx?.sentence ?? widget.entry.sentence,
    );
  }

  @override
  void dispose() {
    _wordCtrl.dispose();
    _senseCtrl.dispose();
    _sentenceCtrl.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (_saving) return;
    setState(() => _saving = true);
    final lexicon =
        ref.read(lexiconDataSourceProvider).asData?.value ??
        InMemoryLexiconDataSource();
    try {
      await ref
          .read(vocabServiceProvider)
          .editContextAndWord(
            entry: widget.entry,
            contextId: widget.targetContext?.id,
            correctedWord: _wordCtrl.text,
            sentence: _sentenceCtrl.text,
            contextSense: _senseCtrl.text,
            lexicon: lexicon,
          );
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    } on VocabEditConflict {
      if (mounted) setState(() => _error = '词条已变化或词形重复。原记录已保留，请检查后重试。');
    } catch (_) {
      if (mounted) setState(() => _error = '修改未保存，原记录已保留，请重试。');
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final labelStyle = TextStyle(
      color: palette.inkSecondary,
      fontSize: LingferTokens.fontSizeCaption,
      fontWeight: FontWeight.w600,
    );
    return LingferBottomSheetShell(
      title: LingferStrings.editContextAndWord,
      maxHeightFactor: 0.86,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text('原词 / 词形', style: labelStyle),
            const SizedBox(height: 6),
            CupertinoTextField(
              key: const Key('vocab_edit_surface_field'),
              controller: _wordCtrl,
              placeholder: '输入原词（自动识别规范词元）',
              padding: const EdgeInsets.all(LingferTokens.space12),
              style: TextStyle(color: palette.ink),
            ),
            const SizedBox(height: LingferTokens.space12),
            Text('在此语境中的释义', style: labelStyle),
            const SizedBox(height: 6),
            CupertinoTextField(
              key: const Key('vocab_edit_sense_field'),
              controller: _senseCtrl,
              placeholder: '例如：统计显著 / 重要的',
              padding: const EdgeInsets.all(LingferTokens.space12),
              style: TextStyle(color: palette.ink),
            ),
            const SizedBox(height: LingferTokens.space12),
            Text('原句（可修正双栏错序或补全缺句）', style: labelStyle),
            const SizedBox(height: 6),
            CupertinoTextField(
              key: const Key('vocab_edit_sentence_field'),
              controller: _sentenceCtrl,
              minLines: 2,
              maxLines: 4,
              placeholder: '补充或修正原句上下文',
              padding: const EdgeInsets.all(LingferTokens.space12),
              style: TextStyle(
                fontFamily: LingferTokens.bodySerifFamily,
                color: palette.ink,
              ),
            ),
            const SizedBox(height: LingferTokens.space24),
            if (_error != null)
              Text(_error!, style: TextStyle(color: palette.ink)),
            LingferPrimaryButton(
              key: const Key('vocab_edit_save_button'),
              label: LingferStrings.saveChanges,
              isLoading: _saving,
              onPressed: _saving ? null : _save,
            ),
          ],
        ),
      ),
    );
  }
}
