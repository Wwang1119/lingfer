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
    if (_wordCtrl.text.trim().isEmpty) {
      setState(() => _error = LingferVocabStrings.wordEmpty);
      return;
    }
    if ((widget.targetContext?.sentence ?? widget.entry.sentence)
            .trim()
            .isNotEmpty &&
        _sentenceCtrl.text.trim().isEmpty) {
      setState(() => _error = LingferVocabStrings.keepSentence);
      return;
    }
    FocusScope.of(context).unfocus();
    setState(() {
      _saving = true;
      _error = null;
    });
    final lexicon =
        ref.read(lexiconDataSourceProvider).asData?.value ??
        InMemoryLexiconDataSource();
    try {
      await ref
          .read(vocabServiceProvider)
          .editContextAndWord(
            entry: widget.entry,
            contextId: widget.targetContext?.id,
            expectedContext: widget.targetContext,
            correctedWord: _wordCtrl.text,
            sentence: _sentenceCtrl.text,
            contextSense: _senseCtrl.text,
            lexicon: lexicon,
          );
      if (mounted && ModalRoute.of(context)?.isCurrent != false) {
        Navigator.of(context).pop(true);
      }
    } on VocabEditConflict {
      if (mounted) setState(() => _error = LingferVocabStrings.duplicate);
    } catch (_) {
      if (mounted) setState(() => _error = LingferVocabStrings.notSaved);
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  Widget _field({
    required String key,
    required String label,
    required String hint,
    required TextEditingController controller,
    required LingferPalette palette,
    bool sentence = false,
    bool sense = false,
  }) {
    final style = TextStyle(
      color: palette.ink,
      fontSize: LingferTokens.fontSizeBody,
      fontFamily: sense
          ? LingferTokens.glossFontFamily
          : LingferTokens.bodySerifFamily,
      fontFamilyFallback: LingferTokens.mixedTextFallback,
    );
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Text(
          label,
          style: TextStyle(
            color: palette.inkSecondary,
            fontSize: LingferTokens.fontSizeCaption,
            fontWeight: FontWeight.w600,
          ),
        ),
        const SizedBox(height: 6),
        Semantics(
          label: label,
          child: CupertinoTextField(
            key: Key(key),
            enabled: !_saving,
            controller: controller,
            minLines: sentence ? 2 : 1,
            maxLines: sentence
                ? 4
                : sense
                ? 3
                : 1,
            textInputAction: sentence
                ? TextInputAction.newline
                : TextInputAction.next,
            autocorrect: sentence,
            placeholder: hint,
            style: style,
            placeholderStyle: style.copyWith(color: palette.inkSecondary),
            padding: const EdgeInsets.all(LingferTokens.space12),
            decoration: BoxDecoration(
              color: palette.surface,
              border: Border.all(color: palette.divider),
              borderRadius: BorderRadius.circular(10),
            ),
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return LingferBottomSheetShell(
      title: LingferStrings.editContextAndWord,
      maxHeightFactor: 0.86,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: <Widget>[
            _field(
              key: 'vocab_edit_surface_field',
              label: LingferVocabStrings.word,
              hint: LingferVocabStrings.wordHint,
              controller: _wordCtrl,
              palette: palette,
            ),
            const SizedBox(height: LingferTokens.space12),
            _field(
              key: 'vocab_edit_sense_field',
              label: LingferVocabStrings.sense,
              hint: LingferVocabStrings.senseHint,
              controller: _senseCtrl,
              palette: palette,
              sense: true,
            ),
            const SizedBox(height: LingferTokens.space12),
            _field(
              key: 'vocab_edit_sentence_field',
              label: LingferVocabStrings.sentence,
              hint: LingferVocabStrings.sentenceHint,
              controller: _sentenceCtrl,
              palette: palette,
              sentence: true,
            ),
            const SizedBox(height: LingferTokens.space24),
            if (_error != null)
              Semantics(
                liveRegion: true,
                child: Text(_error!, style: TextStyle(color: palette.danger)),
              ),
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
