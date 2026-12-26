import 'dart:async';

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../lexicon/data/lexicon_repository.dart';
import '../../lexicon/domain/gloss_selector.dart';
import '../../lexicon/domain/lexicon_models.dart';
import '../../vocab/data/vocab_service.dart';

/// Show the tapped word immediately. An unavailable dictionary must not be
/// confused with an unknown term, or recorded under an unnormalized form.
class WordLookupLoader extends ConsumerStatefulWidget {
  const WordLookupLoader({
    required this.word,
    required this.owner,
    required this.prepare,
    super.key,
  });

  final TappedWordContext word;
  final VocabService owner;
  final Future<Widget?> Function(TappedWordContext, bool Function()) prepare;

  @override
  ConsumerState<WordLookupLoader> createState() => _WordLookupLoaderState();
}

class _WordLookupLoaderState extends ConsumerState<WordLookupLoader> {
  Widget? _sheet;
  final _closed = Completer<void>();
  bool _unavailable = false, _preparingMemory = false;
  bool _stale = false;

  bool _current() =>
      mounted &&
      !_stale &&
      ModalRoute.of(context)?.isCurrent == true &&
      identical(widget.owner.vocabDao, ref.read(vocabServiceProvider).vocabDao);

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _open());
  }

  @override
  void dispose() {
    _closed.complete();
    super.dispose();
  }

  Future<void> _open({bool retry = false}) async {
    if (!_current()) return;
    if (retry) {
      if (!_unavailable) return;
      setState(() => _unavailable = false);
      ref.invalidate(lexiconDataSourceProvider);
    }
    final raw = widget.word;
    var resolved = raw;
    if (raw.entry == null) {
      try {
        final dictionary = await Future.any<LexiconDataSource?>([
          ref.read(lexiconDataSourceProvider.future),
          _closed.future.then((_) => null),
        ]).timeout(const Duration(seconds: 10));
        if (dictionary == null || !_current()) return;
        final match = resolveWordInLexicon(
          surface: raw.surface,
          isSentenceStart: raw.sentence.trimLeft().startsWith(raw.surface),
          lexicon: dictionary,
        );
        if (match != null) {
          resolved = TappedWordContext(
            surface: raw.surface,
            lemma: match.lemma,
            sentence: raw.sentence,
            paragraphId: raw.paragraphId,
            suspectMerged: raw.suspectMerged,
            entry: match.entry,
          );
        }
      } catch (_) {
        if (_current()) setState(() => _unavailable = true);
        return;
      }
    }
    setState(() => _preparingMemory = true);
    final sheet = await widget.prepare(resolved, _current);
    if (_current()) {
      setState(() {
        _stale = sheet == null;
        _sheet = sheet;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final owner = vocabServiceProvider.select((v) => v.vocabDao);
    ref.listen(owner, (previous, next) {
      if (!identical(next, widget.owner.vocabDao)) {
        setState(() => _stale = true);
      }
    });
    final stale = _stale || !identical(ref.read(owner), widget.owner.vocabDao);
    if (!stale && _sheet != null) return _sheet!;
    final label = stale
        ? LingferLookupStrings.profileChanged
        : _unavailable
        ? LingferLookupStrings.dictionaryFailed
        : _preparingMemory
        ? LingferLookupStrings.preparingMemory
        : LingferLookupStrings.preparing;
    return LingferBottomSheetShell(
      title: widget.word.surface,
      maxHeightFactor: .86,
      child: SingleChildScrollView(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          mainAxisSize: MainAxisSize.min,
          children: [
            Semantics(
              liveRegion: true,
              child: Text(
                label,
                style: TextStyle(
                  color: LingferAppTheme.paletteOf(context).inkSecondary,
                  fontSize: LingferTokens.fontSizeBody,
                ),
              ),
            ),
            const SizedBox(height: LingferTokens.space16),
            if (!stale && _unavailable) ...[
              LingferPrimaryButton(
                label: LingferLookupStrings.retryDictionary,
                onPressed: () => _open(retry: true),
              ),
              const SizedBox(height: LingferTokens.space12),
            ],
            LingferSecondaryButton(
              label: LingferStrings.close,
              onPressed: () {
                if (ModalRoute.of(context)?.isCurrent == true) {
                  Navigator.of(context).pop();
                }
              },
            ),
          ],
        ),
      ),
    );
  }
}
