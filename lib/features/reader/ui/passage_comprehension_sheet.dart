import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../core/ai/ai_client.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/providers.dart';
import '../../../core/errors/app_error.dart';
import '../../settings/data/reading_prefs.dart';
import '../domain/book_context_envelope.dart';
import '../domain/reading_mode.dart';
import 'passage_comprehension_cards.dart';

enum ComprehensionTab { translation, guide }

/// Unified half-screen `[译文 | 导读]` comprehension drawer (`Stage G3`, Section 5.3).
/// - Draggable height (`0.36..0.88`), centered `maxWidth: 540` on Fold5 inner screen.
/// - Dual in-memory + SQLite `ai_cache` state so toggling tabs never re-requests.
/// - Auto-selects `学术 / 文学` template from book/mode with 1-tap manual switcher.
class PassageComprehensionSheet extends ConsumerStatefulWidget {
  const PassageComprehensionSheet({
    required this.book,
    required this.chapters,
    required this.selectedText,
    required this.readingMode,
    this.anchorParagraphId,
    this.initialTab = ComprehensionTab.translation,
    super.key,
  });

  final Book book;
  final List<Chapter> chapters;
  final String selectedText;
  final ReadingMode readingMode;
  final String? anchorParagraphId;
  final ComprehensionTab initialTab;

  static Future<void> show({
    required BuildContext context,
    required Book book,
    required List<Chapter> chapters,
    required String selectedText,
    required ReadingMode readingMode,
    String? anchorParagraphId,
    bool openGuideTab = false,
  }) {
    if (selectedText.trim().isEmpty) return Future<void>.value();
    return showModalBottomSheet<void>(
      context: context,
      useRootNavigator: true,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      barrierColor: LingferTokens.scrim,
      builder: (_) => PassageComprehensionSheet(
        book: book,
        chapters: chapters,
        selectedText: selectedText,
        readingMode: readingMode,
        anchorParagraphId: anchorParagraphId,
        initialTab: openGuideTab
            ? ComprehensionTab.guide
            : ComprehensionTab.translation,
      ),
    );
  }

  @override
  ConsumerState<PassageComprehensionSheet> createState() =>
      _PassageComprehensionSheetState();
}

class _PassageComprehensionSheetState
    extends ConsumerState<PassageComprehensionSheet> {
  late ComprehensionTab _activeTab;
  late ComprehensionGuideStyle _style;
  BookContextEnvelope? _baseEnvelope;

  final Map<ComprehensionGuideStyle, String> _txByStyle =
      <ComprehensionGuideStyle, String>{};
  final Map<ComprehensionGuideStyle, String?> _txErrByStyle =
      <ComprehensionGuideStyle, String?>{};
  final Set<ComprehensionGuideStyle> _txLoadingStyles =
      <ComprehensionGuideStyle>{};

  final Map<ComprehensionGuideStyle, PassageExplainResult> _guideByStyle =
      <ComprehensionGuideStyle, PassageExplainResult>{};
  final Map<ComprehensionGuideStyle, String?> _guideErrByStyle =
      <ComprehensionGuideStyle, String?>{};
  final Set<ComprehensionGuideStyle> _guideLoadingStyles =
      <ComprehensionGuideStyle>{};

  StreamSubscription<ComprehensionStreamSnapshot<String>>? _txSub;
  StreamSubscription<ComprehensionStreamSnapshot<PassageExplainResult>>?
      _guideSub;

  String get _bookStylePrefKey => 'lingfer.v2.guide_style.${widget.book.id}';

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTab;
    final savedName =
        ref.read(sharedPreferencesProvider)?.getString(_bookStylePrefKey);
    _style = ComprehensionGuideStyle.values
            .where((s) => s.name == savedName)
            .firstOrNull ??
        ComprehensionGuideStyle.defaultForBook(
          widget.book,
          widget.readingMode,
        );
    WidgetsBinding.instance.addPostFrameCallback((_) => _initAndEnsureActive());
  }

  @override
  void dispose() {
    _txSub?.cancel();
    _guideSub?.cancel();
    super.dispose();
  }

  Future<void> _initAndEnsureActive() async {
    final builder = BookContextEnvelopeBuilder(
      readerDao: ref.read(readerDaoProvider),
    );
    final langCode = ref.read(readingPrefsProvider).readingLanguage.code;
    final env = await builder.build(
      book: widget.book,
      chapters: widget.chapters,
      targetPassage: widget.selectedText,
      style: _style,
      sourceLanguage: langCode,
      anchorParagraphId: widget.anchorParagraphId,
    );
    if (!mounted) return;
    _baseEnvelope = env;
    _ensureTabLoaded(_activeTab, _style);
  }

  void _ensureTabLoaded(ComprehensionTab tab, ComprehensionGuideStyle style) {
    final base = _baseEnvelope;
    if (base == null) return;
    final env = base.withStyle(style);
    if (tab == ComprehensionTab.translation) {
      if (_txByStyle.containsKey(style) || _txLoadingStyles.contains(style)) {
        return;
      }
      _startTranslationStream(env, style);
    } else {
      if (_guideByStyle.containsKey(style) ||
          _guideLoadingStyles.contains(style)) {
        return;
      }
      _startGuideStream(env, style);
    }
  }

  void _startTranslationStream(
    BookContextEnvelope env,
    ComprehensionGuideStyle style,
  ) {
    _txSub?.cancel();
    setState(() {
      _txLoadingStyles.add(style);
      _txErrByStyle.remove(style);
    });
    _txSub = ref
        .read(aiClientProvider)
        .streamContextualTranslate(envelope: env)
        .listen(
      (snap) {
        if (!mounted) return;
        setState(() {
          _txByStyle[style] = snap.value;
          if (snap.isDone) _txLoadingStyles.remove(style);
        });
      },
      onError: (Object err) {
        if (!mounted) return;
        setState(() {
          _txLoadingStyles.remove(style);
          _txErrByStyle[style] = err is LingferError
              ? err.userMessage
              : LingferStrings.paragraphTranslationFailed;
        });
      },
    );
  }

  void _startGuideStream(
    BookContextEnvelope env,
    ComprehensionGuideStyle style,
  ) {
    _guideSub?.cancel();
    setState(() {
      _guideLoadingStyles.add(style);
      _guideErrByStyle.remove(style);
    });
    _guideSub = ref
        .read(aiClientProvider)
        .streamPassageExplain(envelope: env)
        .listen(
      (snap) {
        if (!mounted) return;
        setState(() {
          _guideByStyle[style] = snap.value;
          if (snap.isDone) _guideLoadingStyles.remove(style);
        });
      },
      onError: (Object err) {
        if (!mounted) return;
        setState(() {
          _guideLoadingStyles.remove(style);
          _guideErrByStyle[style] = err is LingferError
              ? err.userMessage
              : LingferStrings.passageGuideFailed;
        });
      },
    );
  }

  void _switchTab(ComprehensionTab? next) {
    if (next == null || next == _activeTab) return;
    setState(() => _activeTab = next);
    _ensureTabLoaded(next, _style);
  }

  void _toggleStyle() {
    final next = _style == ComprehensionGuideStyle.academic
        ? ComprehensionGuideStyle.literary
        : ComprehensionGuideStyle.academic;
    setState(() => _style = next);
    unawaited(
      ref.read(sharedPreferencesProvider)?.setString(_bookStylePrefKey, next.name),
    );
    _ensureTabLoaded(_activeTab, next);
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    return DraggableScrollableSheet(
      initialChildSize: 0.56,
      minChildSize: 0.36,
      maxChildSize: 0.88,
      expand: false,
      builder: (ctx, scrollCtrl) {
        return Align(
          alignment: Alignment.bottomCenter,
          child: ConstrainedBox(
            constraints: const BoxConstraints(
              maxWidth: LingferTokens.sheetMaxWidth,
            ),
            child: DecoratedBox(
              decoration: BoxDecoration(
                color: palette.surface,
                borderRadius: const BorderRadius.vertical(
                  top: Radius.circular(LingferTokens.sheetRadius),
                ),
              ),
              child: SafeArea(
                top: false,
                child: Column(
                  children: <Widget>[
                    ComprehensionSheetHeader(
                      isGuideTab: _activeTab == ComprehensionTab.guide,
                      isAcademicStyle:
                          _style == ComprehensionGuideStyle.academic,
                      palette: palette,
                      onTabChanged: (guide) => _switchTab(
                        guide
                            ? ComprehensionTab.guide
                            : ComprehensionTab.translation,
                      ),
                      onSwitchStyleLink: _toggleStyle,
                    ),
                    Expanded(
                      child: ListView(
                        controller: scrollCtrl,
                        padding: const EdgeInsets.fromLTRB(
                          LingferTokens.space24,
                          LingferTokens.space8,
                          LingferTokens.space24,
                          LingferTokens.space24,
                        ),
                        children: <Widget>[
                          if (_activeTab == ComprehensionTab.translation)
                            _buildTranslationPane(palette)
                          else
                            _buildGuidePane(palette),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildTranslationPane(LingferPalette palette) {
    final text = _txByStyle[_style] ?? '';
    final err = _txErrByStyle[_style];
    final loading = _txLoadingStyles.contains(_style);

    if (err != null && text.isEmpty) {
      return ComprehensionErrorRetryBlock(
        message: err,
        palette: palette,
        onRetry: () {
          _txByStyle.remove(_style);
          _ensureTabLoaded(ComprehensionTab.translation, _style);
        },
      );
    }
    if (text.isEmpty && loading) {
      return ComprehensionSkeleton(palette: palette);
    }
    return SelectionArea(
      child: Text(
        text,
        style: TextStyle(
          color: palette.ink,
          fontSize: LingferTokens.fontSizeBody,
          height: 1.62,
        ),
      ),
    );
  }

  Widget _buildGuidePane(LingferPalette palette) {
    final res = _guideByStyle[_style];
    final err = _guideErrByStyle[_style];
    final loading = _guideLoadingStyles.contains(_style);
    final roleTitle = _style == ComprehensionGuideStyle.academic
        ? LingferStrings.guideSectionArgumentRole
        : LingferStrings.guideSectionLiteraryRole;

    if (err != null && (res == null || !res.hasAnyContent)) {
      return ComprehensionErrorRetryBlock(
        message: err,
        palette: palette,
        onRetry: () {
          _guideByStyle.remove(_style);
          _ensureTabLoaded(ComprehensionTab.guide, _style);
        },
      );
    }
    if ((res == null || !res.hasAnyContent) && loading) {
      return ComprehensionSkeleton(palette: palette);
    }
    if (res == null) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: <Widget>[
        GuideSectionCard(
          label: LingferStrings.guideSectionCore,
          body: res.coreMeaning,
          palette: palette,
        ),
        if (res.roleInContext.isNotEmpty) ...<Widget>[
          const SizedBox(height: LingferTokens.space12),
          GuideSectionCard(
            label: roleTitle,
            body: res.roleInContext,
            palette: palette,
          ),
        ],
        if (res.keyPoints.isNotEmpty) ...<Widget>[
          const SizedBox(height: LingferTokens.space12),
          GuideKeyPointsCard(points: res.keyPoints, palette: palette),
        ],
      ],
    );
  }
}
