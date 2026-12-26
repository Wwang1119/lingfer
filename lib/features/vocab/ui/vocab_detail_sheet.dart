import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/vocab_dao.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/vocab_service.dart';
import 'vocab_actions.dart';
import 'vocab_fix_word_dialog.dart';
import 'vocab_profile_widgets.dart';
import 'vocab_screen.dart';
import 'vocab_source_and_edit_sheets.dart';

/// Multi-context vocabulary detail sheet (`L1.1`, `L1.2`, & `L1.4`):
/// - Lists all saved usage contexts with provenance (`词典释义 / AI 语境 / 已修订`);
/// - Supports choosing primary context (`设为主例句`), editing word/sense/sentence,
///   deleting individual contexts, and verified jump-to-source with missing-file recovery.
class VocabDetailSheet extends ConsumerStatefulWidget {
  const VocabDetailSheet({required this.item, this.onJumpToSource, super.key});

  final VocabWithSource item;
  final VoidCallback? onJumpToSource;

  @override
  ConsumerState<VocabDetailSheet> createState() => _VocabDetailSheetState();
}

class _VocabDetailSheetState extends ConsumerState<VocabDetailSheet> {
  bool _isLoadingBackfill = false;
  bool _editing = false;

  @override
  void initState() {
    super.initState();
    _tryBackfillIfNeeded();
  }

  Future<void> _tryBackfillIfNeeded() async {
    final primary = widget.item.primaryContext;
    final currentSense =
        primary?.contextSense ?? widget.item.entry.contextSense;
    if (currentSense.trim().isNotEmpty) return;
    setState(() => _isLoadingBackfill = true);
    try {
      await ref
          .read(vocabServiceProvider)
          .backfillContextSenseIfNeeded(
            widget.item.entry,
            targetContext: primary,
          );
    } catch (_) {
      // Dictionary and saved meanings remain usable without the optional AI.
    } finally {
      if (mounted) setState(() => _isLoadingBackfill = false);
    }
  }

  VocabWithSource _resolveLiveItem() {
    final list = ref.watch(vocabListStreamProvider).asData?.value;
    if (list != null) {
      for (final v in list) {
        if (v.entry.id == widget.item.entry.id) return v;
      }
    }
    return widget.item;
  }

  Future<void> _changeSavedCard(
    VocabWithSource item, {
    bool remove = false,
  }) async {
    if (_editing) return;
    setState(() => _editing = true);
    try {
      final operation = remove
          ? confirmRemoveSavedCard(context, ref, item)
          : applyVocabChange(
              context,
              () => ref.read(vocabServiceProvider).toggleSavedCard(item),
            );
      final ok = await operation;
      if (ok && mounted && ModalRoute.of(context)?.isCurrent == true) {
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) setState(() => _editing = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final liveItem = _resolveLiveItem();
    final entry = liveItem.entry;
    final contexts = liveItem.contexts;

    return LingferBottomSheetShell(
      title: entry.lemma,
      maxHeightFactor: 0.86,
      trailing: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 148),
        child: contexts.length >= 2
            ? LingferLevelBadge(
                label: LingferStrings.contextsCountBadge(contexts.length),
                highlighted: true,
              )
            : LingferLevelBadge(label: liveItem.displaySourceTitle),
      ),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _buildDictionarySection(palette, entry),
            const SizedBox(height: LingferTokens.space16),
            if (contexts.isNotEmpty) ...<Widget>[
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: <Widget>[
                  Text(
                    LingferStrings.savedContextsHeader,
                    style: TextStyle(
                      color: palette.inkSecondary,
                      fontSize: LingferTokens.fontSizeCaption,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (_isLoadingBackfill)
                    const CupertinoActivityIndicator(radius: 8),
                ],
              ),
              const SizedBox(height: LingferTokens.space8),
              for (final ctx in contexts) ...<Widget>[
                VocabContextCard(
                  item: liveItem,
                  contextRow: ctx,
                  totalContexts: contexts.length,
                  onCloseDetailSheet: () => Navigator.of(context).pop(),
                ),
                const SizedBox(height: LingferTokens.space12),
              ],
            ] else
              _buildNoContextFallback(context, palette, entry),
            const SizedBox(height: LingferTokens.space4),
            VocabArchiveExplanationCard(
              profile: liveItem.profile,
              isKnownOrMastered: liveItem.isMastered,
              isLearningInVocab: !liveItem.isMastered,
              lemma: entry.lemma,
            ),
            const SizedBox(height: LingferTokens.space12),
            LingferSecondaryButton(
              label: liveItem.isMastered
                  ? LingferStrings.relearnAction
                  : LingferStrings.markMasteredAction,
              icon: liveItem.isMastered
                  ? CupertinoIcons.refresh
                  : CupertinoIcons.checkmark_circle,
              onPressed: () => _changeSavedCard(liveItem),
            ),
            const SizedBox(height: LingferTokens.space8),
            CupertinoButton(
              padding: const EdgeInsets.symmetric(
                vertical: LingferTokens.space8,
              ),
              onPressed: () async {
                final fixed = await LingferBottomSheetShell.show<bool>(
                  context: context,
                  builder: (_) => VocabFixWordSheet(entry: entry),
                );
                if (fixed == true && context.mounted) {
                  Navigator.of(context).pop();
                }
              },
              child: Text(
                LingferStrings.vocabFixWrongWord,
                style: TextStyle(
                  color: palette.inkSecondary,
                  fontSize: LingferTokens.fontSizeCaption,
                ),
              ),
            ),
            CupertinoButton(
              key: const Key('vocab_delete_saved_card'),
              padding: const EdgeInsets.symmetric(vertical: 8),
              onPressed: _editing
                  ? null
                  : () => _changeSavedCard(liveItem, remove: true),
              child: Text(
                LingferStrings.removeSavedCard,
                style: TextStyle(
                  color: palette.danger,
                  fontSize: LingferTokens.fontSizeCaption,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildDictionarySection(LingferPalette palette, VocabEntry entry) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: <Widget>[
        Text(
          LingferStrings.dictionarySenseLabel,
          style: TextStyle(
            color: palette.inkSecondary,
            fontSize: LingferTokens.fontSizeCaption,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: LingferTokens.space4),
        Text(
          entry.dictSense.isNotEmpty
              ? entry.dictSense
              : LingferStrings.wordNotInDictionary,
          style: TextStyle(
            color: palette.ink,
            fontSize: LingferTokens.fontSizeBody,
            height: 1.45,
          ),
        ),
      ],
    );
  }

  Widget _buildNoContextFallback(
    BuildContext context,
    LingferPalette palette,
    VocabEntry entry,
  ) {
    return LingferSurfaceCard(
      padding: const EdgeInsets.all(LingferTokens.space12),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: <Widget>[
          if (entry.contextSense.trim().isNotEmpty) ...<Widget>[
            Row(
              children: <Widget>[
                Expanded(
                  child: Text(
                    entry.contextSense,
                    style: TextStyle(
                      color: palette.ink,
                      fontSize: LingferTokens.fontSizeBody,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                VocabSenseSourcePill(senseSource: entry.senseSource),
              ],
            ),
            const SizedBox(height: LingferTokens.space8),
          ],
          Text(
            '当前未关联原句，仍可按词义正常复习；你也可以手动补充例句或修订释义。',
            style: TextStyle(
              color: palette.inkSecondary,
              fontSize: LingferTokens.fontSizeCaption,
              height: 1.45,
            ),
          ),
          const SizedBox(height: LingferTokens.space8),
          CupertinoButton(
            key: const Key('vocab_detail_edit_no_context'),
            padding: EdgeInsets.zero,
            minimumSize: const Size(44, 30),
            onPressed: () => LingferBottomSheetShell.show<bool>(
              context: context,
              builder: (_) => VocabContextEditSheet(entry: entry),
            ),
            child: Text(
              LingferStrings.editContextAndWord,
              style: TextStyle(
                color: palette.brand,
                fontSize: LingferTokens.fontSizeCaption,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
