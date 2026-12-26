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
import '../../settings/ui/settings_privacy_sheet.dart';
import '../domain/book_context_envelope.dart';
import '../domain/reading_mode.dart';
import 'passage_comprehension_cards.dart';
import 'passage_panel.dart';
import 'passage_run.dart';

enum ComprehensionTab { translation, guide }

/// Unified half-screen `[译文 | 导读]` comprehension drawer (`Stage G3`, Section 5.3).
/// - Draggable height (`0.36..0.88`), centered `maxWidth: 500` on Fold5 inner screen.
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
  final _translations = <ComprehensionGuideStyle, PassageRun<String>>{};
  final _guides = <ComprehensionGuideStyle, PassageRun<PassageExplainResult>>{};
  final _offsets = <(ComprehensionTab, ComprehensionGuideStyle), double>{};
  ScrollController? _scroll;
  bool _showingPrivacy = false;

  PassageRun<String> get _translation => _translations.putIfAbsent(
    _style,
    () => PassageRun(
      fallback: LingferStrings.paragraphTranslationFailed,
      onChanged: _refresh,
    ),
  );
  PassageRun<PassageExplainResult> get _guide => _guides.putIfAbsent(
    _style,
    () => PassageRun(
      fallback: LingferStrings.passageGuideFailed,
      onChanged: _refresh,
    ),
  );
  bool get _isGuide => _activeTab == ComprehensionTab.guide;
  PassageRun<Object> get _current => _isGuide ? _guide : _translation;
  (ComprehensionTab, ComprehensionGuideStyle) get _key => (_activeTab, _style);

  void _refresh() {
    if (mounted) setState(() {});
  }

  String get _bookStylePrefKey => 'lingfer.v2.guide_style.${widget.book.id}';

  @override
  void initState() {
    super.initState();
    _activeTab = widget.initialTab;
    final savedName = ref
        .read(sharedPreferencesProvider)
        ?.get(_bookStylePrefKey);
    _style =
        ComprehensionGuideStyle.values
            .where((s) => s.name == savedName)
            .firstOrNull ??
        ComprehensionGuideStyle.defaultForBook(widget.book, widget.readingMode);
    WidgetsBinding.instance.addPostFrameCallback((_) => _initAndEnsureActive());
  }

  void _cancelStreams() {
    for (final run in [..._translations.values, ..._guides.values]) {
      run.detach();
    }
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
      _ensureActive();
    } catch (_) {
      if (mounted) setState(() => _contextFailed = true);
    }
  }

  void _ensureActive({bool retry = false}) {
    final base = _baseEnvelope;
    if (base == null) return;
    final env = base.withStyle(_style);
    final ai = ref.read(aiClientProvider);
    final authorized = _current.awaitingConsent && ai.aliyunAllowed;
    if (_isGuide) {
      _guide.start(
        (request) =>
            ai.streamPassageExplain(envelope: env, cancellation: request),
        retry: retry || authorized,
      );
    } else {
      _translation.start(
        (request) =>
            ai.streamContextualTranslate(envelope: env, cancellation: request),
        retry: retry || authorized,
      );
    }
  }

  void _select(ComprehensionTab tab, ComprehensionGuideStyle style) {
    if ((_activeTab, _style) == (tab, style)) return;
    final scroll = _scroll;
    if (scroll != null && scroll.hasClients) {
      _offsets[_key] = scroll.offset;
    }
    if (style != _style) _cancelStreams();
    setState(() {
      _style = style;
      _activeTab = tab;
    });
    _ensureActive();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _key != (tab, style)) return;
      final controller = _scroll;
      if (controller == null || !controller.hasClients) return;
      final offset = _offsets[_key] ?? 0;
      controller.jumpTo(offset.clamp(0.0, controller.position.maxScrollExtent));
    });
  }

  Future<void> _toggleStyle() async {
    final next = _style == ComprehensionGuideStyle.academic
        ? ComprehensionGuideStyle.literary
        : ComprehensionGuideStyle.academic;
    _select(_activeTab, next);
    try {
      await ref
          .read(sharedPreferencesProvider)
          ?.setString(_bookStylePrefKey, next.name);
    } catch (_) {
      // The current lens remains usable even if preferences are unavailable.
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);
    final run = _current;
    return PassagePanel(
      palette: palette,
      isGuide: _isGuide,
      isAcademic: _style == ComprehensionGuideStyle.academic,
      changeTab: (guide) => _select(
        guide ? ComprehensionTab.guide : ComprehensionTab.translation,
        _style,
      ),
      changeStyle: _toggleStyle,
      onScrollReady: (scroll) => _scroll = scroll,
      onStop: run.loading ? run.stop : null,
      child: _body(palette, run),
    );
  }

  Widget _body(LingferPalette palette, PassageRun<Object> run) {
    if (_contextFailed) {
      return ComprehensionErrorRetryBlock(
        message: LingferPassageStrings.readFailed,
        palette: palette,
        onRetry: _initAndEnsureActive,
      );
    }
    final error = run.error;
    if (error != null) return _error(error, palette);
    final content = run.value;
    if (content is String && content.isNotEmpty) {
      return SelectionArea(
        child: Text(
          content,
          style: TextStyle(
            color: palette.ink,
            fontSize: LingferTokens.fontSizeBody,
            height: 1.62,
          ),
        ),
      );
    }
    if (content is PassageExplainResult && content.hasAnyContent) {
      final role = _style == ComprehensionGuideStyle.academic
          ? LingferStrings.guideSectionArgumentRole
          : LingferStrings.guideSectionLiteraryRole;
      return SelectionArea(
        child: GuideResultBody(
          result: content,
          roleTitle: role,
          palette: palette,
        ),
      );
    }
    return ComprehensionSkeleton(palette: palette);
  }

  Widget _error(LingferError error, LingferPalette palette) {
    final ai = ref.read(aiClientProvider);
    final gated =
        _current.awaitingConsent && ai.canEnableAliyun && !ai.aliyunAllowed;
    final message = switch (error.kind) {
      LingferErrorKind.unconfiguredAi when gated =>
        LingferPassageStrings.consent,
      LingferErrorKind.unconfiguredAi => LingferPassageStrings.unconfigured,
      LingferErrorKind.offline => LingferPassageStrings.offline,
      LingferErrorKind.timeout => LingferPassageStrings.timeout,
      _ => error.userMessage,
    };
    final retry =
        error.kind.isRecoverableAiError ||
        (_current.awaitingConsent && ai.canEnableAliyun);
    final key = _key;
    return ComprehensionErrorRetryBlock(
      palette: palette,
      message: message,
      actionLabel: gated ? LingferLookupStrings.consent : LingferStrings.retry,
      onRetry: !retry
          ? null
          : () async {
              if (_showingPrivacy || key != _key || _current.error != error) {
                return;
              }
              if (gated) {
                _showingPrivacy = true;
                try {
                  await SettingsPrivacySheet.showForReading(context);
                } finally {
                  _showingPrivacy = false;
                }
                if (!mounted || key != _key || !ai.aliyunAllowed) return;
              }
              _ensureActive(retry: true);
            },
    );
  }
}
