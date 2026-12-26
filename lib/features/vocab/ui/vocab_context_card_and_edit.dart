import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/vocab_dao.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/vocab_service.dart';
import '../domain/review_quiz_engine.dart';
import 'vocab_actions.dart';
import 'vocab_context_editor.dart';
import 'vocab_source_and_edit_sheets.dart'
    show VocabSenseSourcePill, navigateToVerifiedVocabSource;
export 'vocab_context_editor.dart';

/// Individual saved context card inside [VocabDetailSheet] (`L1.2` & `L1.4`).
class VocabContextCard extends ConsumerStatefulWidget {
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
  ConsumerState<VocabContextCard> createState() => _VocabContextCardState();
}

class _VocabContextCardState extends ConsumerState<VocabContextCard> {
  bool _busy = false;
  VocabContext get row => widget.contextRow;
  VocabWithSource get item => widget.item;
  String get _title => row.bookId.isEmpty && row.bookTitleSnapshot.isEmpty
      ? LingferVocabStrings.localExample
      : item.titleForContext(row);
  Future<void> _run(Future<void> Function() task) async {
    if (_busy) return;
    setState(() => _busy = true);
    try {
      await task();
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _primary() async {
    final example = row;
    await applyVocabChange(
      context,
      () => ref
          .read(vocabServiceProvider)
          .setPrimaryContext(
            vocabId: item.entry.id,
            contextId: example.id,
            expected: example,
          ),
    );
  }

  Future<void> _editor() async {
    final example = row;
    final entry = item.entry;
    await LingferBottomSheetShell.show<bool>(
      context: context,
      builder: (_) =>
          VocabContextEditSheet(entry: entry, targetContext: example),
    );
  }

  Future<void> _jump() => navigateToVerifiedVocabSource(
    context: context,
    ref: ref,
    entry: item.entry,
    targetContext: row,
    fallbackTitle: _title,
    onBeforePushReader: widget.onCloseDetailSheet,
  );

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final sense = row.contextSense.trim().isNotEmpty
        ? row.contextSense.trim()
        : item.entry.dictSense.split('\n').first.trim();
    final span = locateTargetWordSpan(
      sentence: row.sentence,
      surface: row.surface,
      lemma: item.entry.lemma,
    );
    return Container(
      key: ValueKey<String>('vocab_context_card_${row.id}'),
      padding: const EdgeInsets.fromLTRB(12, 12, 12, 4),
      decoration: BoxDecoration(
        color: palette.background,
        borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
        border: Border.all(
          color: row.isPrimary && widget.totalContexts > 1
              ? palette.brand.withValues(alpha: .45)
              : palette.divider,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _header(palette),
          if (sense.isNotEmpty) ...[
            const SizedBox(height: LingferTokens.space8),
            Text(
              sense,
              style: TextStyle(
                color: palette.ink,
                fontSize: LingferTokens.fontSizeBody,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
          if (row.sentence.trim().isNotEmpty) ...[
            const SizedBox(height: LingferTokens.space8),
            _buildHighlightedSentence(palette, row.sentence, span),
          ],
          const SizedBox(height: LingferTokens.space8),
          _source(palette),
          Container(height: 1, color: palette.divider),
          _controls(palette),
        ],
      ),
    );
  }

  Widget _header(LingferPalette palette) => Wrap(
    spacing: 8,
    runSpacing: 6,
    crossAxisAlignment: WrapCrossAlignment.center,
    children: [
      if (row.isPrimary)
        LingferLevelBadge(
          label: LingferStrings.primaryContextBadge,
          highlighted: widget.totalContexts > 1,
        ),
      VocabSenseSourcePill(senseSource: row.senseSource),
      Text(
        '${LingferStrings.reviewSurfaceFormLabel}：${row.surface}',
        style: TextStyle(
          fontFamily: LingferTokens.bodySerifFamily,
          fontFamilyFallback: LingferTokens.mixedTextFallback,
          color: palette.inkSecondary,
          fontSize: LingferTokens.fontSizeCaption,
        ),
      ),
    ],
  );

  String get _sourceAction {
    if (item.isBookLiveForContext(row)) {
      return '${LingferStrings.jumpToSource} · $_title';
    }
    if (row.bookId.isEmpty && row.bookTitleSnapshot.isEmpty) {
      return LingferVocabStrings.associate;
    }
    if (_title == LingferStrings.deletedBookPlaceholder) {
      return LingferVocabStrings.recover;
    }
    return '${LingferVocabStrings.recover} · $_title';
  }

  Widget _source(LingferPalette palette) => CupertinoButton(
    key: ValueKey('jump_ctx_source_${row.id}'),
    padding: const EdgeInsets.symmetric(vertical: 6),
    minimumSize: const Size(48, 48),
    onPressed: _busy ? null : () => _run(_jump),
    child: Row(
      children: [
        Icon(CupertinoIcons.book, size: 18, color: palette.brand),
        const SizedBox(width: 8),
        Expanded(
          child: Text(
            _sourceAction,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: TextStyle(
              color: palette.brand,
              fontSize: LingferTokens.fontSizeCaption,
              fontWeight: FontWeight.w600,
            ),
          ),
        ),
        Icon(CupertinoIcons.chevron_right, size: 16, color: palette.brand),
      ],
    ),
  );

  Widget _controls(LingferPalette palette) {
    Widget button(
      String prefix,
      String label,
      Color ink,
      Future<void> Function() action,
    ) => CupertinoButton(
      key: ValueKey('${prefix}_${row.id}'),
      minimumSize: const Size(48, 48),
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 4),
      onPressed: _busy ? null : () => _run(action),
      child: Text(
        label,
        textAlign: TextAlign.center,
        style: TextStyle(
          color: ink,
          fontSize: LingferTokens.fontSizeCaption,
          fontWeight: FontWeight.w600,
        ),
      ),
    );
    return Wrap(
      alignment: WrapAlignment.end,
      spacing: 12,
      children: [
        if (!row.isPrimary)
          button(
            'set_primary_ctx',
            LingferStrings.setAsPrimaryContext,
            palette.brand,
            _primary,
          ),
        button(
          'edit_ctx',
          LingferVocabStrings.edit,
          palette.inkSecondary,
          _editor,
        ),
        button(
          'delete_ctx',
          LingferStrings.deleteSingleContext,
          palette.danger,
          () async {
            await confirmRemoveExample(context, ref, item, row);
          },
        ),
      ],
    );
  }

  Widget _buildHighlightedSentence(
    LingferPalette palette,
    String sentence,
    (int, int)? span,
  ) {
    final style = TextStyle(
      fontFamily: LingferTokens.bodySerifFamily,
      fontFamilyFallback: LingferTokens.mixedTextFallback,
      color: palette.ink,
      fontSize: LingferTokens.fontSizeBody - 1,
      height: 1.5,
    );
    if (span == null) return Text(sentence, style: style);
    return Text.rich(
      TextSpan(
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
