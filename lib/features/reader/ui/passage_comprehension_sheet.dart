import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/ai_status_strings.dart';
import '../../settings/ui/settings_privacy_sheet.dart';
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
    this.sourcePdfPage,
    this.initialTab = ComprehensionTab.translation,
    super.key,
  });

  final Book book;
  final List<Chapter> chapters;
  final String selectedText;
  final ReadingMode readingMode;
  final String? anchorParagraphId;
  final int? sourcePdfPage;
  final ComprehensionTab initialTab;

  static Future<void> show({
    required BuildContext context,
    required Book book,
    required List<Chapter> chapters,
    required String selectedText,
    required ReadingMode readingMode,
    String? anchorParagraphId,
    int? sourcePdfPage,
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
        sourcePdfPage: sourcePdfPage,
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
  bool _contextFailed = false;
  AiCancellation? _txRequest, _guideRequest;
  final _unrecoverable = <(ComprehensionTab, ComprehensionGuideStyle)>{};

  final Map<ComprehensionGuideStyle, String> _txByStyle =
      <ComprehensionGuideStyle, String>{};
  final Map<ComprehensionGuideStyle, String> _txLivePartialByStyle =
      <ComprehensionGuideStyle, String>{};
  final Map<ComprehensionGuideStyle, String?> _txErrByStyle =
      <ComprehensionGuideStyle, String?>{};
  final Set<ComprehensionGuideStyle> _txLoadingStyles =
      <ComprehensionGuideStyle>{};

  final Map<ComprehensionGuideStyle, PassageExplainResult> _guideByStyle =
      <ComprehensionGuideStyle, PassageExplainResult>{};
  final Map<ComprehensionGuideStyle, PassageExplainResult>
  _guideLivePartialByStyle = <ComprehensionGuideStyle, PassageExplainResult>{};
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
    final savedName = ref
        .read(sharedPreferencesProvider)
        ?.getString(_bookStylePrefKey);
    _style =
        ComprehensionGuideStyle.values
            .where((s) => s.name == savedName)
            .firstOrNull ??
        ComprehensionGuideStyle.defaultForBook(widget.book, widget.readingMode);
    WidgetsBinding.instance.addPostFrameCallback((_) => _initAndEnsureActive());
  }

  Future<void> _unsubscribe(StreamSubscription<Object?>? subscription) async {
    try {
      await subscription?.cancel();
    } on LingferError {
      // An async generator may complete cancellation with its pending
      // transport error. It no longer belongs to an active view.
    }
  }

  void _cancelStreams() {
    _txRequest?.cancel();
    _guideRequest?.cancel();
    unawaited(_unsubscribe(_txSub));
    _txSub = null;
    unawaited(_unsubscribe(_guideSub));
    _guideSub = null;
    _txLivePartialByStyle.clear();
    _guideLivePartialByStyle.clear();
    _txLoadingStyles.clear();
    _guideLoadingStyles.clear();
  }

  @override
  void dispose() {
    _cancelStreams();
    super.dispose();
  }

  Future<void> _initAndEnsureActive() async {
    if (!mounted) return;
    if (_contextFailed) setState(() => _contextFailed = false);
    try {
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
        sourcePdfPage: widget.sourcePdfPage,
      );
      if (!mounted) return;
      _baseEnvelope = env;
      _ensureTabLoaded(_activeTab, _style);
    } catch (_) {
      if (mounted) setState(() => _contextFailed = true);
    }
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
    unawaited(_unsubscribe(_txSub));
    _txSub = null;
    _txRequest?.cancel();
    final request = _txRequest = AiCancellation();
    setState(() {
      _txLoadingStyles.add(style);
      _txErrByStyle.remove(style);
      _txLivePartialByStyle.remove(style);
    });
    _txSub = ref
        .read(aiClientProvider)
        .streamContextualTranslate(envelope: env, cancellation: request)
        .listen(
          (snap) {
            if (!mounted || request.isCancelled) return;
            setState(() {
              if (snap.isDone) {
                _txByStyle[style] = snap.value;
                _txLivePartialByStyle.remove(style);
                _txLoadingStyles.remove(style);
              } else {
                _txLivePartialByStyle[style] = snap.value;
              }
            });
          },
          onError: (Object err) {
            if (!mounted || request.isCancelled) return;
            setState(() {
              _txLoadingStyles.remove(style);
              // Discard incomplete partial output so it is never mistaken for a finished result (`AI1`).
              _txLivePartialByStyle.remove(style);
              if (err is LingferError && !err.kind.isRecoverableAiError) {
                _unrecoverable.add((ComprehensionTab.translation, style));
              }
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
    unawaited(_unsubscribe(_guideSub));
    _guideSub = null;
    _guideRequest?.cancel();
    final request = _guideRequest = AiCancellation();
    setState(() {
      _guideLoadingStyles.add(style);
      _guideErrByStyle.remove(style);
      _guideLivePartialByStyle.remove(style);
    });
    _guideSub = ref
        .read(aiClientProvider)
        .streamPassageExplain(envelope: env, cancellation: request)
        .listen(
          (snap) {
            if (!mounted || request.isCancelled) return;
            setState(() {
              if (snap.isDone) {
                _guideByStyle[style] = snap.value;
                _guideLivePartialByStyle.remove(style);
                _guideLoadingStyles.remove(style);
              } else {
                _guideLivePartialByStyle[style] = snap.value;
              }
            });
          },
          onError: (Object err) {
            if (!mounted || request.isCancelled) return;
            setState(() {
              _guideLoadingStyles.remove(style);
              _guideLivePartialByStyle.remove(style);
              if (err is LingferError && !err.kind.isRecoverableAiError) {
                _unrecoverable.add((ComprehensionTab.guide, style));
              }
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
    _cancelStreams();
    setState(() => _style = next);
    unawaited(
      ref
          .read(sharedPreferencesProvider)
          ?.setString(_bookStylePrefKey, next.name),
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
                          if (_contextFailed)
                            ComprehensionErrorRetryBlock(
                              message: '暂时无法读取原文，请稍后重试。',
                              palette: palette,
                              onRetry: _initAndEnsureActive,
                            )
                          else if (_baseEnvelope == null)
                            ComprehensionSkeleton(palette: palette)
                          else if (_activeTab == ComprehensionTab.translation)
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

  Widget _error(String message, LingferPalette palette) {
    final ai = ref.read(aiClientProvider);
    final gated =
        message == LingferAiStatusStrings.aliyunConsentOff &&
        ai.canEnableAliyun;
    final retry = gated || !_unrecoverable.contains((_activeTab, _style));
    return ComprehensionErrorRetryBlock(
      palette: palette,
      message: message,
      actionLabel: gated ? '联网说明' : LingferStrings.retry,
      onRetry: !retry
          ? null
          : () async {
              if (gated) {
                await SettingsPrivacySheet.showForReading(context);
                if (!mounted || !ai.aliyunAllowed) return;
              }
              _unrecoverable.remove((_activeTab, _style));
              _ensureTabLoaded(_activeTab, _style);
            },
    );
  }

  Widget _buildTranslationPane(LingferPalette palette) {
    final completed = _txByStyle[_style];
    final liveText = completed ?? _txLivePartialByStyle[_style] ?? '';
    final err = _txErrByStyle[_style];
    final loading = _txLoadingStyles.contains(_style);

    if (err != null && completed == null) {
      return _error(err, palette);
    }
    if (liveText.isEmpty && loading) {
      return ComprehensionSkeleton(palette: palette);
    }
    return SelectionArea(
      child: Text(
        liveText,
        style: TextStyle(
          color: palette.ink,
          fontSize: LingferTokens.fontSizeBody,
          height: 1.62,
        ),
      ),
    );
  }

  Widget _buildGuidePane(LingferPalette palette) {
    final completed = _guideByStyle[_style];
    final res = completed ?? _guideLivePartialByStyle[_style];
    final err = _guideErrByStyle[_style];
    final loading = _guideLoadingStyles.contains(_style);
    final roleTitle = _style == ComprehensionGuideStyle.academic
        ? LingferStrings.guideSectionArgumentRole
        : LingferStrings.guideSectionLiteraryRole;

    if (err != null && completed == null) {
      return _error(err, palette);
    }
    if ((res == null || !res.hasAnyContent) && loading) {
      return ComprehensionSkeleton(palette: palette);
    }
    if (res == null) return const SizedBox.shrink();
    return GuideResultBody(result: res, roleTitle: roleTitle, palette: palette);
  }
}
