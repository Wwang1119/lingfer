import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/vocab_dao.dart';
import '../../../shared/widgets/widgets.dart';
import '../../lexicon/data/lexicon_repository.dart';
import '../../lexicon/domain/lexicon_models.dart';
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
    if (raw.isEmpty || _submitting) return;
    setState(() => _submitting = true);
    final lexicon =
        ref.read(lexiconDataSourceProvider).asData?.value ??
        _EmptyLexiconFallback();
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
      if (applied) {
        Navigator.of(context).pop(true);
      } else {
        setState(
          () => _error = _isSplitMode ? '请至少输入两个不同的词，用空格分隔。' : '词条已变化，请重新打开。',
        );
      }
    } on VocabEditConflict {
      if (mounted) setState(() => _error = '这个词已存在或重复输入，原卡片已保留。');
    } catch (_) {
      if (mounted) setState(() => _error = '修改未保存，原卡片已保留，请重试。');
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return LingferBottomSheetShell(
      title: LingferStrings.vocabFixWrongWord,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          CupertinoSlidingSegmentedControl<bool>(
            groupValue: _isSplitMode,
            onValueChanged: (v) {
              if (v != null) setState(() => _isSplitMode = v);
            },
            children: const <bool, Widget>{
              false: Text(LingferStrings.vocabFixRenameTab),
              true: Text(LingferStrings.vocabFixSplitTab),
            },
          ),
          const SizedBox(height: LingferTokens.space16),
          CupertinoTextField(
            controller: _textCtrl,
            autofocus: true,
            placeholder: _isSplitMode
                ? LingferStrings.vocabFixSplitHint
                : LingferStrings.vocabFixRenameHint,
            padding: const EdgeInsets.all(LingferTokens.space12),
            style: TextStyle(
              color: palette.ink,
              fontSize: LingferTokens.fontSizeBody,
            ),
          ),
          const SizedBox(height: LingferTokens.space16),
          if (_error != null)
            Text(_error!, style: TextStyle(color: palette.ink)),
          LingferPrimaryButton(
            label: LingferStrings.vocabFixApply,
            onPressed: _submitting ? null : _submit,
          ),
        ],
      ),
    );
  }
}

class _EmptyLexiconFallback implements LexiconDataSource {
  @override
  LexiconEntry? lookup(String word) => null;

  @override
  String? lemmaOf(String form) => null;

  @override
  Set<String> get stopwords => const <String>{};

  @override
  List<LexiconEntry> sampleByLevel({
    required int targetLevel,
    int limit = 80,
  }) => const <LexiconEntry>[];
}
