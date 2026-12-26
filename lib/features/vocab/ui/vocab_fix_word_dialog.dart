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

/// Sheet for fixing or splitting a glued PDF vocab word (`P0-4` / `R16`).
class VocabFixWordSheet extends ConsumerStatefulWidget {
  const VocabFixWordSheet({required this.entry, super.key});

  final VocabEntry entry;

  @override
  ConsumerState<VocabFixWordSheet> createState() => _VocabFixWordSheetState();
}

class _VocabFixWordSheetState extends ConsumerState<VocabFixWordSheet> {
  bool _isSplitMode = false;
  late final TextEditingController _textCtrl;
  bool _submitting = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _textCtrl = TextEditingController(text: widget.entry.surface);
  }

  @override
  void dispose() {
    _textCtrl.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final raw = _textCtrl.text.trim();
    if (_submitting) return;
    if (raw.isEmpty) {
      setState(() => _error = LingferVocabStrings.wordEmpty);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() => _submitting = true);
    final lexicon =
        ref.read(lexiconDataSourceProvider).asData?.value ??
        InMemoryLexiconDataSource();
    final svc = ref.read(vocabServiceProvider);

    try {
      var applied = false;
      if (_isSplitMode) {
        final count = await svc.splitVocabEntry(
          oldEntry: widget.entry,
          spaceSeparatedWords: raw,
          lexicon: lexicon,
        );
        applied = count > 0;
      } else {
        applied = await svc.replaceVocabWord(
          oldEntry: widget.entry,
          correctedWord: raw,
          lexicon: lexicon,
        );
      }
      if (!mounted) return;
      if (applied && ModalRoute.of(context)?.isCurrent != false) {
        Navigator.of(context).pop(true);
      } else {
        setState(
          () => _error = _isSplitMode
              ? LingferVocabStrings.splitNeedsTwo
              : LingferStrings.vocabEntryChanged,
        );
      }
    } on VocabEditConflict {
      if (mounted) setState(() => _error = LingferVocabStrings.splitCollision);
    } catch (_) {
      if (mounted) setState(() => _error = LingferVocabStrings.notSaved);
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return LingferBottomSheetShell(
      title: LingferStrings.vocabFixWrongWord,
      maxHeightFactor: .86,
      child: SingleChildScrollView(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            CupertinoSlidingSegmentedControl<bool>(
              groupValue: _isSplitMode,
              onValueChanged: (v) {
                if (v != null && !_submitting) {
                  setState(() {
                    _isSplitMode = v;
                    _error = null;
                  });
                }
              },
              children: const <bool, Widget>{
                false: Text(LingferStrings.vocabFixRenameTab),
                true: Text(LingferStrings.vocabFixSplitTab),
              },
            ),
            const SizedBox(height: LingferTokens.space16),
            CupertinoTextField(
              controller: _textCtrl,
              enabled: !_submitting,
              textInputAction: TextInputAction.done,
              onSubmitted: (_) => _submit(),
              autofocus: true,
              placeholder: _isSplitMode
                  ? LingferStrings.vocabFixSplitHint
                  : LingferStrings.vocabFixRenameHint,
              padding: const EdgeInsets.all(LingferTokens.space12),
              autocorrect: false,
              style: TextStyle(
                fontFamily: LingferTokens.bodySerifFamily,
                fontFamilyFallback: LingferTokens.mixedTextFallback,
                color: palette.ink,
                fontSize: LingferTokens.fontSizeBody,
              ),
            ),
            const SizedBox(height: LingferTokens.space16),
            if (_error != null)
              Semantics(
                liveRegion: true,
                child: Text(_error!, style: TextStyle(color: palette.danger)),
              ),
            LingferPrimaryButton(
              label: LingferStrings.vocabFixApply,
              isLoading: _submitting,
              onPressed: _submitting ? null : _submit,
            ),
          ],
        ),
      ),
    );
  }
}
