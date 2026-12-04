import 'dart:async';
import 'dart:io';
import 'dart:math' as math;

import 'package:flutter/cupertino.dart';
import 'package:flutter/material.dart' as material;
import 'package:flutter/services.dart';
import 'package:syncfusion_flutter_pdf/pdf.dart';
import 'package:syncfusion_flutter_pdfviewer/pdfviewer.dart';

import '../../features/companion/page_translation.dart';
import '../../features/companion/page_translation_view.dart';
import '../../features/companion/reading_assistant.dart';
import '../../features/companion/reading_preferences.dart';
import '../../models/book.dart';
import '../../services/ai_consent_store.dart';
import '../../services/ai_translation_service.dart';
import '../../widgets/ai_consent_panel.dart';
import '../../widgets/apple_glass_sheet.dart';
import '../../widgets/book_display_title.dart';

class PdfReaderPage extends StatefulWidget {
  const PdfReaderPage({
    super.key,
    required this.book,
    this.translationService,
    this.readingAssistant,
  });

  final Book book;
  final AiTranslationService? translationService;
  final ReadingAssistant? readingAssistant;

  @override
  State<PdfReaderPage> createState() => _PdfReaderPageState();
}

class _PdfReaderPageState extends State<PdfReaderPage> {
  final PdfViewerController _pdfController = PdfViewerController();

  late final AiTranslationService _ai =
      widget.translationService ??
      AiTranslationService(
        proxyUrl: const String.fromEnvironment('DEEPSEEK_PROXY_URL'),
        appSecret: const String.fromEnvironment('APP_SECRET'),
      );

  final ValueNotifier<String> _glassSelectedText = ValueNotifier<String>('');
  bool _glassVisible = false;
  AppleGlassDock _glassDock = AppleGlassDock.bottom;
  PdfTextSelectionChangedDetails? _selection;
  Timer? _selectionRebuild;
  PdfDocument? _document;
  int _page = 1;
  ReadingAssistant? _ownedPageAssistant;
  PageTranslator? _pageTranslator;

  @override
  void dispose() {
    _selectionRebuild?.cancel();
    _pdfController.dispose();
    _glassSelectedText.dispose();
    _ownedPageAssistant?.dispose();
    super.dispose();
  }

  void _onTextSelectionChanged(PdfTextSelectionChangedDetails details) {
    final next = details.selectedText?.trim().isNotEmpty == true
        ? details
        : null;
    final previous = _selection;
    if (next?.selectedText == previous?.selectedText &&
        next?.globalSelectedRegion == previous?.globalSelectedRegion) {
      return;
    }

    // The panel translates the selection the reader explicitly chose.
    final closePanel =
        _glassVisible &&
        next != null &&
        next.selectedText != _glassSelectedText.value;
    if (closePanel) _glassVisible = false;
    _selection = next;
    if ((next == null) == (previous == null) && !closePanel) return;
    // The viewer can report a selection during paint or while tearing down.
    _selectionRebuild ??= Timer(Duration.zero, () {
      _selectionRebuild = null;
      if (mounted) setState(() {});
    });
  }

  void _clearSelection() {
    setState(() {
      _selection = null;
      _glassVisible = false;
    });
    _pdfController.clearSelection();
  }

  Future<void> _copySelection() async {
    final selection = _selection;
    final text = selection?.selectedText;
    if (text == null) return;

    try {
      await Clipboard.setData(ClipboardData(text: text));
      if (!mounted) return;
      if (identical(_selection, selection)) _clearSelection();
      _showMessage('已复制');
    } on PlatformException {
      if (mounted) _showMessage('复制失败，请重试');
    }
  }

  void _showMessage(String message) {
    material.ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(
        material.SnackBar(
          content: Text(message),
          duration: const Duration(seconds: 2),
        ),
      );
  }

  void _onDocumentLoaded(PdfDocumentLoadedDetails details) {
    if (!mounted || identical(_document, details.document)) return;
    setState(() => _document = details.document);
  }

  void _onPageChanged(PdfPageChangedDetails details) =>
      _page = details.newPageNumber;

  void _openPageComparison() {
    final document = _document;
    final page = _page;
    if (document == null || page < 1 || page > document.pages.count) return;

    final String text;
    try {
      final lines = PdfTextExtractor(document)
          .extractTextLines(startPageIndex: page - 1, endPageIndex: page - 1);
      text = _joinPdfLines(lines);
    } catch (_) {
      _showMessage('本页文字提取失败。可长按可选文字单独查看。');
      return;
    }
    if (text.isEmpty) {
      _showMessage('本页没有可提取的文字。扫描件需要先做 OCR，再导入带文字层的 PDF。');
      return;
    }
    final translator = _pageTranslator ??= PageTranslator(
      widget.readingAssistant ?? (_ownedPageAssistant ??= ReadingAssistant()),
    );
    Navigator.of(context).push<void>(
      material.MaterialPageRoute<void>(
        builder: (_) =>
            _PdfPageComparison(page: page, text: text, translator: translator),
      ),
    );
  }

  // PDF text layers often split visual lines rather than logical paragraphs.
  // Preserve the extractor's reading order and group lines within a text block.
  String _joinPdfLines(List<TextLine> lines) {
    final text = StringBuffer();
    TextLine? previous;
    for (final line in lines) {
      final content = line.text.trim();
      if (content.isEmpty) continue;
      if (previous != null) {
        final step = line.bounds.top - previous.bounds.top;
        final size = math.max(line.fontSize, previous.fontSize);
        final startsBlock =
            step <= 0 ||
            step > size * 1.65 ||
            line.bounds.left - previous.bounds.left > size ||
            (line.fontSize - previous.fontSize).abs() > size * .18;
        text.write(startsBlock ? '\n' : ' ');
      }
      text.write(content);
      previous = line;
    }
    return text.toString();
  }

  void _openExplanation() {
    final selection = _selection;
    final text = selection?.selectedText;
    if (text == null) return;

    final center = selection?.globalSelectedRegion?.center.dy;
    _glassSelectedText.value = text;
    setState(() {
      _glassDock =
          center != null && center > MediaQuery.sizeOf(context).height / 2
          ? AppleGlassDock.top
          : AppleGlassDock.bottom;
      _glassVisible = true;
    });
  }

  Widget _selectionAction(String label, VoidCallback onPressed) => Flexible(
    child: CupertinoButton(
      padding: const EdgeInsets.symmetric(horizontal: 10),
      minimumSize: const Size(44, 44),
      onPressed: onPressed,
      child: FittedBox(fit: BoxFit.scaleDown, child: Text(label, maxLines: 1)),
    ),
  );

  @override
  Widget build(BuildContext context) {
    const bg = Color(0xFFF6F4EE);
    final title = widget.book.displayTitle.trim();
    final hasSelection = _selection != null;

    final viewer = switch (widget.book.source) {
      BookSource.asset || BookSource.mock => SfPdfViewer.asset(
        widget.book.locator,
        controller: _pdfController,
        enableTextSelection: true,
        onTextSelectionChanged: _onTextSelectionChanged,
        canShowTextSelectionMenu: false,
        onDocumentLoaded: _onDocumentLoaded,
        onPageChanged: _onPageChanged,
      ),
      BookSource.localFile => SfPdfViewer.file(
        File(widget.book.locator),
        controller: _pdfController,
        enableTextSelection: true,
        onTextSelectionChanged: _onTextSelectionChanged,
        canShowTextSelectionMenu: false,
        onDocumentLoaded: _onDocumentLoaded,
        onPageChanged: _onPageChanged,
      ),
    };

    return material.Scaffold(
      backgroundColor: bg,
      body: material.Material(
        color: bg,
        child: CupertinoPageScaffold(
          navigationBar: CupertinoNavigationBar(
            backgroundColor: bg,
            border: null,
            middle: hasSelection
                ? Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _selectionAction('复制', _copySelection),
                      _selectionAction('看中文', _openExplanation),
                    ],
                  )
                : Text(
                    title.isEmpty ? 'PDF' : title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
            leading: material.Tooltip(
              message: '返回',
              child: CupertinoButton(
                padding: EdgeInsets.zero,
                minimumSize: const Size(44, 44),
                onPressed: () => Navigator.of(context).maybePop(),
                child: const Icon(
                  CupertinoIcons.chevron_back,
                  size: 20,
                  color: Color(0xFF3D3A34),
                ),
              ),
            ),
            trailing: hasSelection
                ? material.Tooltip(
                    message: '清除选区',
                    child: CupertinoButton(
                      padding: EdgeInsets.zero,
                      minimumSize: const Size(44, 44),
                      onPressed: _clearSelection,
                      child: const Icon(CupertinoIcons.clear, size: 20),
                    ),
                  )
                : CupertinoButton(
                    padding: const EdgeInsets.symmetric(horizontal: 6),
                    minimumSize: const Size(44, 44),
                    onPressed: _document == null ? null : _openPageComparison,
                    child: const Text('本页对照', style: TextStyle(fontSize: 15)),
                  ),
          ),
          child: DecoratedBox(
            decoration: const BoxDecoration(color: bg),
            child: Stack(
              children: [
                // Keep the PDF content out of the Home Indicator area.
                SafeArea(top: false, child: viewer),
                if (_glassVisible)
                  Positioned.fill(
                    child: AppleGlassPanel(
                      selectedTextListenable: _glassSelectedText,
                      dock: _glassDock,
                      initialLevel: widget.book.defaultLevel,
                      ai: _ai,
                      onDismiss: () => setState(() => _glassVisible = false),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _PdfPageComparison extends StatefulWidget {
  const _PdfPageComparison({
    required this.page,
    required this.text,
    required this.translator,
  });

  final int page;
  final String text;
  final PageTranslator translator;

  @override
  State<_PdfPageComparison> createState() => _PdfPageComparisonState();
}

class _PdfPageComparisonState extends State<_PdfPageComparison> {
  late List<TranslatedParagraph> _parts = TranslatedParagraph.split(
    widget.text,
  );
  String? _error;
  bool _loading = false;
  bool _needsConsent = false;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) unawaited(_translate());
    });
  }

  Future<void> _translate() async {
    final route = ModalRoute.of(context);
    bool isCurrent() => mounted && route?.isCurrent != false;
    if (_loading || !isCurrent()) return;
    setState(() {
      _loading = true;
      _needsConsent = false;
      _error = null;
    });
    try {
      await widget.translator.translate(
        widget.text,
        ReadingLanguage.auto,
        ReadingLanguage.zh,
        isCurrent: isCurrent,
        onUpdate: (parts) {
          if (isCurrent()) setState(() => _parts = parts);
        },
      );
    } on AssistantUnavailable catch (error) {
      if (!isCurrent()) return;
      final allowed = await AiConsentStore.isAllowed();
      if (isCurrent()) {
        setState(() {
          _needsConsent = !allowed;
          _error = allowed ? error.message : '联网 AI 尚未允许。仍可阅读本页原文。';
        });
      }
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _openConsent() async {
    await showAiConsentPanel(context);
    if (mounted) await _translate();
  }

  @override
  Widget build(BuildContext context) => material.Scaffold(
    appBar: material.AppBar(
      title: Text('第 ${widget.page} 页'),
      leadingWidth: 78,
      leading: material.TextButton(
        onPressed: () => Navigator.of(context).maybePop(),
        child: const Text('原版'),
      ),
    ),
    body: SafeArea(
      top: false,
      child: Column(
        children: [
          if (_needsConsent)
            material.TextButton(
              onPressed: _openConsent,
              child: const Text('联网 AI 设置'),
            ),
          Expanded(
            child: PageTranslationView(
              parts: _parts,
              loading: _loading,
              error: _error,
              onRetry: _needsConsent ? null : _translate,
            ),
          ),
        ],
      ),
    ),
  );
}
