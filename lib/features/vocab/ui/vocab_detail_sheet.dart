import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/vocab_dao.dart';
import '../../../shared/widgets/widgets.dart';
import '../data/vocab_service.dart';

/// Detail sheet for a saved vocabulary entry with offline contextSense backfill
/// and jump-to-source-paragraph navigation (`T3.3`).
class VocabDetailSheet extends ConsumerStatefulWidget {
  const VocabDetailSheet({
    required this.item,
    required this.onJumpToSource,
    super.key,
  });

  final VocabWithSource item;
  final VoidCallback? onJumpToSource;

  @override
  ConsumerState<VocabDetailSheet> createState() => _VocabDetailSheetState();
}

class _VocabDetailSheetState extends ConsumerState<VocabDetailSheet> {
  String? _contextSense;
  bool _isLoadingBackfill = false;

  @override
  void initState() {
    super.initState();
    _contextSense = widget.item.entry.contextSense.trim().isNotEmpty
        ? widget.item.entry.contextSense
        : null;
    if (_contextSense == null) {
      _tryBackfill();
    }
  }

  Future<void> _tryBackfill() async {
    setState(() => _isLoadingBackfill = true);
    final filled = await ref
        .read(vocabServiceProvider)
        .backfillContextSenseIfNeeded(widget.item.entry);
    if (mounted) {
      setState(() {
        _contextSense = filled;
        _isLoadingBackfill = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final entry = widget.item.entry;

    return LingferBottomSheetShell(
      title: entry.lemma,
      trailing: LingferLevelBadge(label: widget.item.bookTitle),
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            Text(
              LingferStrings.senseInContextLabel,
              style: TextStyle(
                color: palette.inkSecondary,
                fontSize: LingferTokens.fontSizeCaption,
                fontWeight: FontWeight.w600,
              ),
            ),
            const SizedBox(height: LingferTokens.space4),
            if (_isLoadingBackfill)
              const Align(
                alignment: Alignment.centerLeft,
                child: CupertinoActivityIndicator(),
              )
            else
              Text(
                _contextSense ?? LingferStrings.contextSenseUnavailable,
                style: TextStyle(
                  color: _contextSense != null
                      ? palette.ink
                      : palette.inkSecondary,
                  fontSize: LingferTokens.fontSizeBody,
                  fontWeight: FontWeight.w600,
                ),
              ),
            const SizedBox(height: LingferTokens.space16),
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
              ),
            ),
            const SizedBox(height: LingferTokens.space16),
            Container(
              padding: const EdgeInsets.all(LingferTokens.space12),
              decoration: BoxDecoration(
                color: palette.background,
                borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
                border: Border.all(color: palette.divider),
              ),
              child: Text(
                entry.sentence,
                style: TextStyle(
                  fontFamily: LingferTokens.bodySerifFamily,
                  color: palette.ink,
                  fontSize: LingferTokens.fontSizeBody,
                  height: 1.5,
                ),
              ),
            ),
            if (widget.item.bookExists && widget.onJumpToSource != null) ...<Widget>[
              const SizedBox(height: LingferTokens.space24),
              LingferPrimaryButton(
                label: LingferStrings.jumpToSource,
                icon: CupertinoIcons.book,
                onPressed: () {
                  Navigator.of(context).pop();
                  widget.onJumpToSource!();
                },
              ),
            ],
          ],
        ),
      ),
    );
  }
}
