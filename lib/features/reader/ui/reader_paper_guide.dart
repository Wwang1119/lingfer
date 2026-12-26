part of 'reader_screen.dart';

extension _ReaderPaperGuide on _ReaderScreenState {
  Future<void> _openPaper() async {
    final window = _window;
    if (!mounted ||
        _showingPaper ||
        _isLoading ||
        window == null ||
        window.book.sourceType != 'pdf') {
      return;
    }
    final epoch = _navigationEpoch;
    _showingPaper = true;
    _helper?.cancelPrefetch();
    _parallelQueue?.clearPending();
    if (_toolbarVisible) _update(() => _toolbarVisible = false);
    try {
      final store = ref.read(appDatabaseProvider);
      final pdf = ref.read(pdfImporterProvider);
      final path = BookStoragePaths.resolvePath(window.book.filePath);
      final source = await LingferBottomSheetShell.show<PaperSourceLine>(
        context: context,
        builder: (_) => PaperGuideSheet(
          book: window.book,
          repository: PaperIndexer(store),
          visit: _paper,
          pageCount: path == null || !isNativePdfBookAvailable(window)
              ? null
              : () => pdf.verifiedPageCount(path),
        ),
      );
      if (!mounted || epoch != _navigationEpoch) return;
      if (source != null) {
        await _navigate(
          paragraph: source.anchor.id,
          offset: source.start,
          remember: !_readingEvidence,
          proof: source,
        );
      } else if (_paper.index == null && _readingEvidence) {
        _update(() => _readingEvidence = false);
      }
    } finally {
      _showingPaper = false;
    }
  }

  Widget _paperReturnButton(BuildContext context) {
    final p = LingferAppTheme.paletteOf(context);
    return Positioned(
      bottom: 12,
      left: 16,
      right: 16,
      child: SafeArea(
        top: false,
        child: Align(
          alignment: Alignment.bottomCenter,
          child: Material(
            color: p.brand,
            elevation: 3,
            borderRadius: BorderRadius.circular(28),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Flexible(
                  child: TextButton.icon(
                    key: const Key('paper_return'),
                    onPressed: _openPaper,
                    style: TextButton.styleFrom(
                      foregroundColor: p.onBrand,
                      minimumSize: const Size(72, 48),
                    ),
                    icon: const Icon(CupertinoIcons.arrow_uturn_left, size: 18),
                    label: const Text('返回导读'),
                  ),
                ),
                IconButton(
                  key: const Key('paper_dismiss_return'),
                  tooltip: '隐藏返回导读按钮',
                  onPressed: () {
                    _update(() => _readingEvidence = false);
                    _triggerPrefetchAroundViewport();
                  },
                  icon: Icon(CupertinoIcons.xmark, color: p.onBrand, size: 18),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
