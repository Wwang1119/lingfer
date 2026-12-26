import 'package:flutter/cupertino.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/tables.dart';
import '../../../core/db/providers.dart';
import '../../../core/db/vocab_dao.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/vocab_service.dart';
import '../domain/vocab_notebook.dart';
import '../domain/vocab_profile_explainer.dart';
import 'vocab_actions.dart';
import 'vocab_detail_sheet.dart';
import 'vocab_tile_summary.dart';
import 'vocab_profile_widgets.dart';

export 'vocab_profile_widgets.dart' show EmptyVocabPlaceholderCard;
export 'vocab_source_picker_sheet.dart' show VocabDueReviewHeaderCard;

/// A lazy sliver sharing the same viewport as the review and filter controls.
class GroupedVocabList extends StatelessWidget {
  const GroupedVocabList({
    required this.results,
    required this.groupDates,
    super.key,
  });
  final NotebookResults results;
  final bool groupDates;

  static String _formatDate(DateTime dt) {
    final d = dt.toLocal();
    return '${d.year}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';
  }

  Widget _row(int index) {
    if (index < results.saved.length) {
      final match = results.saved[index];
      return VocabEntryTile(
        key: ValueKey((match.row.id, match.row.usageId)),
        item: match,
      );
    }
    final known = results.known[index - results.saved.length];
    return KnownWordEntryTile(key: ValueKey(known.lemma), profile: known);
  }

  String _label(int index) => index < results.saved.length
      ? _formatDate(results.saved[index].row.created)
      : LingferVocabStrings.knownGroup;
  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.textScalerOf(context).scale(16);
    final total = results.count;
    return SliverLayoutBuilder(
      builder: (context, bounds) {
        if (bounds.crossAxisExtent >= 640 && size <= 19) {
          return SliverList.builder(
            itemCount: (total + 1) ~/ 2,
            itemBuilder: (context, row) => Padding(
              padding: const EdgeInsets.only(bottom: LingferTokens.space12),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Expanded(child: _row(row * 2)),
                  const SizedBox(width: LingferTokens.space16),
                  Expanded(
                    child: row * 2 + 1 < total
                        ? _row(row * 2 + 1)
                        : const SizedBox.shrink(),
                  ),
                ],
              ),
            ),
          );
        }
        return SliverList.builder(
          itemCount: total,
          itemBuilder: (context, index) {
            final label = _label(index);
            return Padding(
              padding: const EdgeInsets.only(bottom: LingferTokens.space8),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  if ((index == results.saved.length || groupDates) &&
                      (index == 0 || _label(index - 1) != label))
                    _GroupHeading(label: label),
                  _row(index),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

class _GroupHeading extends StatelessWidget {
  const _GroupHeading({required this.label});
  final String label;
  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return Padding(
      padding: const EdgeInsets.only(
        top: LingferTokens.space12,
        bottom: LingferTokens.space8,
      ),
      child: LayoutBuilder(
        builder: (context, bounds) => Row(
          children: [
            ConstrainedBox(
              constraints: BoxConstraints(
                maxWidth: (bounds.maxWidth - 24).clamp(0, double.infinity),
              ),
              child: Semantics(
                header: true,
                child: Text(
                  label,
                  style: TextStyle(
                    color: palette.inkSecondary,
                    fontSize: LingferTokens.fontSizeCaption - 1,
                    fontWeight: FontWeight.w600,
                    letterSpacing: 0.4,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ),
            ),
            const SizedBox(width: LingferTokens.space8),
            Expanded(
              child: Container(
                height: .75,
                color: palette.divider.withValues(alpha: .75),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class VocabEntryTile extends ConsumerStatefulWidget {
  const VocabEntryTile({required this.item, super.key});
  final NotebookMatch item;
  @override
  ConsumerState<VocabEntryTile> createState() => _VocabEntryTileState();
}

class _VocabEntryTileState extends ConsumerState<VocabEntryTile> {
  bool _busy = false;
  NotebookMatch get item => widget.item;
  bool _same(NotebookMatch shown) =>
      item.row == shown.row && item.contextCount == shown.contextCount;

  /// Resolve just one card before opening the sheet, confirming a swipe or
  /// changing its status. Do not bind an old action to a recycled list tile.
  Future<VocabWithSource> _read(NotebookMatch shown) async {
    final dao = ref.read(vocabDaoProvider);
    final full = await dao.transaction(
      () => dao.getVocabWithSourceById(shown.row.id),
    );
    if (full == null ||
        full.entry.lemma != shown.row.lemma ||
        full.entry.status != shown.row.status ||
        full.contexts.length != shown.contextCount ||
        (shown.row.usageId != null &&
            !full.contexts.any((c) => c.id == shown.row.usageId))) {
      throw const ReviewSnapshotChanged();
    }
    return full;
  }

  Future<void> _handle({bool remove = false}) async {
    if (_busy) return;
    _busy = true;
    final shown = item;
    final dao = ref.read(vocabDaoProvider);
    try {
      late final VocabWithSource full;
      final ok = await applyVocabChange(context, () async {
        full = await _read(shown);
      });
      if (!ok ||
          !mounted ||
          !_same(shown) ||
          !identical(dao, ref.read(vocabDaoProvider)) ||
          ModalRoute.of(context)?.isCurrent == false) {
        return;
      }
      if (remove) {
        await confirmRemoveSavedCard(context, ref, full);
        return;
      }
      HapticFeedback.lightImpact();
      FocusScope.of(context).unfocus();
      await LingferBottomSheetShell.show<void>(
        context: context,
        builder: (_) => VocabDetailSheet(
          item: full,
          initialContextId: shown.row.usageId == full.primaryContext?.id
              ? null
              : shown.row.usageId,
        ),
      );
    } finally {
      _busy = false;
    }
  }

  Widget _sourceOrAction(BuildContext context, LingferPalette palette) {
    if (item.isMastered) {
      return VocabTileAction(
        label: LingferStrings.relearnAction,
        onPressed: () async {
          final service = ref.read(vocabServiceProvider);
          final shown = item;
          final full = await _read(shown);
          if (mounted &&
              _same(shown) &&
              identical(service, ref.read(vocabServiceProvider))) {
            await service.toggleSavedCard(full);
          }
        },
      );
    }
    final scale = MediaQuery.textScalerOf(context).scale(12);
    return ConstrainedBox(
      constraints: BoxConstraints(
        maxWidth: scale > 14 || item.contextCount > 1 || item.excerpt != null
            ? 254
            : 112,
      ),
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3.5),
        decoration: BoxDecoration(
          color: palette.background,
          borderRadius: BorderRadius.circular(8),
          border: Border.all(
            color: palette.divider.withValues(alpha: 0.75),
            width: 0.65,
          ),
        ),
        child: Text(
          item.displayTitle,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: TextStyle(
            fontFamily: LingferTokens.bodySerifFamily,
            fontFamilyFallback: LingferTokens.mixedTextFallback,
            color: palette.inkSecondary,
            fontSize: 11.5,
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final briefSense = item.row.sense;
    final provenance = item.contextCount >= 2
        ? LingferStrings.contextsCountBadge(item.contextCount)
        : item.isMastered
        ? provenanceBadgeLabel(
            item.row.stateSource ?? VocabStateSource.unknown,
            isKnownOrMastered: true,
          )
        : null;

    return Dismissible(
      key: ValueKey<String>(item.row.id),
      direction: DismissDirection.endToStart,
      confirmDismiss: (_) async {
        await _handle(remove: true);
        // The database stream owns removal. A failed write or a concurrent
        // change leaves the original card visible and swipeable.
        return false;
      },
      background: Container(
        alignment: Alignment.centerRight,
        padding: const EdgeInsets.symmetric(horizontal: LingferTokens.space16),
        decoration: BoxDecoration(
          color: palette.danger,
          borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
        ),
        child: Icon(CupertinoIcons.delete, color: palette.onBrand),
      ),
      child: Semantics(
        button: true,
        child: LingferSurfaceCard(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 13),
          onTap: _handle,
          child: VocabTileSummary(
            lemma: item.row.lemma,
            sense: briefSense,
            known: item.isMastered,
            provenance: provenance,
            excerpt: item.excerpt,
            trailing: _sourceOrAction(context, palette),
          ),
        ),
      ),
    );
  }
}
