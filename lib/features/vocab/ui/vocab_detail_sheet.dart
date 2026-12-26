import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/vocab_dao.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/notebook_providers.dart';
import '../data/vocab_service.dart';
import 'vocab_actions.dart';
import 'vocab_fix_word_dialog.dart';
import 'vocab_profile_widgets.dart';
import 'vocab_source_and_edit_sheets.dart';

/// Multi-context vocabulary detail sheet (`L1.1`, `L1.2`, & `L1.4`):
/// - Lists all saved usage contexts with provenance (`词典释义 / AI 语境 / 已修订`);
/// - Supports choosing primary context (`设为主例句`), editing word/sense/sentence,
///   deleting individual contexts, and verified jump-to-source with missing-file recovery.
class VocabDetailSheet extends ConsumerStatefulWidget {
  const VocabDetailSheet({
    required this.item,
    this.initialContextId,
    this.onJumpToSource,
    super.key,
  });

  final VocabWithSource item;
  final String? initialContextId;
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
    final primary =
        widget.item.contexts
            .where((c) => c.id == widget.initialContextId)
            .firstOrNull ??
        widget.item.primaryContext;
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
    final state = ref.watch(notebookCardProvider(widget.item.entry.id));
    final card = state.asData == null ? widget.item : state.asData!.value;
    if (state.hasError || card == null) {
      return _missing(palette, state.hasError);
    }
    final entry = card.entry;
    final contexts = card.contexts.toList();
    final selected = contexts.indexWhere(
      (c) => c.id == widget.initialContextId,
    );
    if (selected > 0) contexts.insert(0, contexts.removeAt(selected));
    return LingferBottomSheetShell(
      title: entry.lemma,
      maxHeightFactor: .86,
      trailing: CupertinoButton(
        padding: EdgeInsets.zero,
        minimumSize: const Size(48, 48),
        onPressed: () => Navigator.of(context).pop(),
        child: Icon(
          CupertinoIcons.xmark_circle,
          color: palette.inkSecondary,
          semanticLabel: LingferStrings.close,
        ),
      ),
      child: CustomScrollView(
        key: ValueKey(contexts.isEmpty),
        slivers: [
          SliverToBoxAdapter(child: _buildDictionarySection(palette, entry)),
          const SliverToBoxAdapter(
            child: SizedBox(height: LingferTokens.space16),
          ),
          if (contexts.isEmpty)
            SliverToBoxAdapter(
              child: _buildNoContextFallback(context, palette, entry),
            )
          else ...[
            SliverToBoxAdapter(child: _header(palette, contexts.length)),
            SliverList.builder(
              itemCount: contexts.length,
              findChildIndexCallback: (key) {
                final index = contexts.indexWhere(
                  (row) => ValueKey(row.id) == key,
                );
                return index < 0 ? null : index;
              },
              itemBuilder: (context, i) => Padding(
                key: ValueKey(contexts[i].id),
                padding: const EdgeInsets.only(bottom: LingferTokens.space12),
                child: VocabContextCard(
                  item: card,
                  contextRow: contexts[i],
                  totalContexts: contexts.length,
                  onCloseDetailSheet: () => Navigator.of(context).pop(),
                ),
              ),
            ),
          ],
          SliverToBoxAdapter(child: _actions(palette, card)),
        ],
      ),
    );
  }

  Widget _missing(LingferPalette palette, bool failed) =>
      LingferBottomSheetShell(
        title: widget.item.entry.lemma,
        child: SingleChildScrollView(
          child: Column(
            children: [
              Text(
                failed
                    ? LingferStrings.vocabLoadFailed
                    : LingferStrings.vocabEntryChanged,
                style: TextStyle(
                  color: palette.ink,
                  fontSize: LingferTokens.fontSizeBody,
                ),
              ),
              const SizedBox(height: LingferTokens.space16),
              LingferSecondaryButton(
                label: failed ? LingferStrings.retry : LingferStrings.close,
                onPressed: failed
                    ? () => ref.invalidate(
                        notebookCardProvider(widget.item.entry.id),
                      )
                    : () => Navigator.of(context).pop(),
              ),
            ],
          ),
        ),
      );

  Widget _header(LingferPalette palette, int count) => Padding(
    padding: const EdgeInsets.only(bottom: LingferTokens.space8),
    child: Wrap(
      spacing: 12,
      runSpacing: 6,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        Text(
          LingferStrings.savedContextsHeader,
          style: TextStyle(
            color: palette.inkSecondary,
            fontSize: LingferTokens.fontSizeCaption,
            fontWeight: FontWeight.w600,
          ),
        ),
        if (count > 1)
          LingferLevelBadge(
            label: LingferStrings.contextsCountBadge(count),
            highlighted: true,
          ),
        if (_isLoadingBackfill) const CupertinoActivityIndicator(radius: 8),
      ],
    ),
  );

  Widget _actions(LingferPalette palette, VocabWithSource liveItem) {
    final entry = liveItem.entry;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        const SizedBox(height: LingferTokens.space8),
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
          onPressed: _editing ? null : () => _changeSavedCard(liveItem),
        ),
        const SizedBox(height: LingferTokens.space8),
        CupertinoButton(
          minimumSize: const Size(48, 48),
          padding: const EdgeInsets.symmetric(vertical: LingferTokens.space8),
          onPressed: () async {
            final fixed = await LingferBottomSheetShell.show<bool>(
              context: context,
              builder: (_) => VocabFixWordSheet(entry: entry),
            );
            if (fixed == true &&
                mounted &&
                ModalRoute.of(context)?.isCurrent != false) {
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
          minimumSize: const Size(48, 48),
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
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: <Widget>[
                Text(
                  entry.contextSense,
                  style: TextStyle(
                    color: palette.ink,
                    fontSize: LingferTokens.fontSizeBody,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                VocabSenseSourcePill(senseSource: entry.senseSource),
              ],
            ),
            const SizedBox(height: LingferTokens.space8),
          ],
          Text(
            entry.sentence.trim().isEmpty
                ? LingferVocabStrings.missingSentence
                : entry.sentence,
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
            minimumSize: const Size(48, 48),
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
