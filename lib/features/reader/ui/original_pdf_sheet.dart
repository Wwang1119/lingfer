import 'dart:typed_data';

import 'package:flutter/cupertino.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../app/strings.dart';
import '../../../app/theme/app_theme.dart';
import '../../../app/theme/tokens.dart';
import '../../../shared/widgets/widgets.dart';
import '../../importer/data/pdf_importer.dart';

/// Modal sheet rendering original PDF pages via Apple PDFKit for side-by-side
/// layout inspection (`T4.1` rule 3: "看原版").
class OriginalPdfSheet extends ConsumerStatefulWidget {
  const OriginalPdfSheet({
    required this.pdfPath,
    required this.title,
    super.key,
  });

  final String pdfPath;
  final String title;

  @override
  ConsumerState<OriginalPdfSheet> createState() => _OriginalPdfSheetState();
}

class _OriginalPdfSheetState extends ConsumerState<OriginalPdfSheet> {
  int _pageCount = 1;
  int _pageIndex = 0;
  Uint8List? _pagePng;
  bool _isLoading = true;

  @override
  void initState() {
    super.initState();
    _initPdf();
  }

  Future<void> _initPdf() async {
    final pdf = ref.read(pdfImporterProvider);
    final count = await pdf.getPageCount(widget.pdfPath);
    if (!mounted) {
      return;
    }
    setState(() => _pageCount = count > 0 ? count : 1);
    await _loadPage(0);
  }

  Future<void> _loadPage(int index) async {
    final clamped = index.clamp(0, _pageCount - 1);
    setState(() {
      _pageIndex = clamped;
      _isLoading = true;
    });
    final bytes = await ref.read(pdfImporterProvider).renderPagePng(
          path: widget.pdfPath,
          pageIndex: clamped,
        );
    if (mounted) {
      setState(() {
        _pagePng = bytes;
        _isLoading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final palette = LingferAppTheme.paletteOf(context);

    return LingferBottomSheetShell(
      title: LingferStrings.viewOriginalPdf,
      maxHeightFactor: 0.88,
      trailing: Text(
        '${_pageIndex + 1} / $_pageCount',
        style: TextStyle(
          color: palette.inkSecondary,
          fontSize: LingferTokens.fontSizeCaption,
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: <Widget>[
          Expanded(
            child: Container(
              decoration: BoxDecoration(
                color: palette.background,
                borderRadius: BorderRadius.circular(LingferTokens.cardRadius),
                border: Border.all(color: palette.divider),
              ),
              child: _isLoading
                  ? const Center(child: CupertinoActivityIndicator())
                  : _pagePng != null
                      ? InteractiveViewer(
                          minScale: 1.0,
                          maxScale: 4.0,
                          child: Image.memory(_pagePng!, fit: BoxFit.contain),
                        )
                      : Center(
                          child: Text(
                            widget.title,
                            style: TextStyle(
                              color: palette.inkSecondary,
                              fontSize: LingferTokens.fontSizeCaption,
                            ),
                          ),
                        ),
            ),
          ),
          const SizedBox(height: LingferTokens.space12),
          Row(
            children: <Widget>[
              Expanded(
                child: LingferSecondaryButton(
                  label: '上一页',
                  onPressed:
                      _pageIndex > 0 ? () => _loadPage(_pageIndex - 1) : null,
                ),
              ),
              const SizedBox(width: LingferTokens.space12),
              Expanded(
                child: LingferSecondaryButton(
                  label: '下一页',
                  onPressed: _pageIndex + 1 < _pageCount
                      ? () => _loadPage(_pageIndex + 1)
                      : null,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
