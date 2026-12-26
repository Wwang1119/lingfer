part of 'library_screen.dart';

mixin _ShelfScans on ConsumerState<LibraryScreen> {
  bool _isBusy = false;
  String? _scanProgressText;
  ScanCancelToken? _scanCancelToken;
  String? _errorBanner;

  @override
  void dispose() {
    _scanCancelToken?.cancel();
    super.dispose();
  }

  void _revealStatus() {
    FocusScope.of(context).unfocus();
    final scroll = PrimaryScrollController.maybeOf(context);
    if (scroll != null && scroll.hasClients) scroll.jumpTo(0);
  }

  void _showFailure(String message) {
    if (!mounted) return;
    setState(() => _errorBanner = message);
    _revealStatus();
  }

  Future<void> _pickPhotos({required bool camera}) async {
    final token = ScanCancelToken(preview: ref.read(aiClientProvider));
    final service = ref.read(scanImportServiceProvider);
    try {
      final images = await pickScanImages(ref, camera: camera);
      if (images.isEmpty || !mounted) return;
      if (ref.read(scanImportServiceProvider) != service) {
        _showFailure(LingferShelfStrings.scanChanged);
        return;
      }
      final paths = camera ? images : await _preview(images);
      if (!mounted || paths == null || paths.isEmpty) return;
      await _runScanImport(paths, service, token);
    } on PlatformException catch (err) {
      _showFailure(pickerFailure(err.code, fromCamera: camera));
    } catch (_) {
      _showFailure(LingferShelfStrings.scanFailed);
    }
  }

  Future<List<String>?> _preview(
    List<String> paths, {
    Book? append,
    bool missing = false,
  }) {
    final language = scanLanguageNotice(
      ref.read(readingPrefsProvider).readingLanguage,
      ref.read(aiClientProvider).isConfigured,
    );
    return PhotoSelectionPreviewSheet.show(
      context: context,
      initialPaths: paths,
      append: append != null,
      notice: [
        if (append != null) LingferShelfStrings.recoveredAppend(append.title),
        if (missing) LingferShelfStrings.recoveredAppendMissing,
        language,
      ].join('\n'),
    );
  }

  Future<void> _reviewRecovered(RecoveredPhotos item) async {
    final owner = ref.read(activeProfileProvider);
    final inbox = ref.read(scanRecoveryProvider);
    if (inbox == null ||
        !item.belongsTo(owner) ||
        item.paths.isEmpty ||
        _isBusy) {
      return;
    }
    setState(() {
      _isBusy = true;
      _errorBanner = null;
    });
    try {
      final dao = ref.read(booksDaoProvider);
      final target = item.append
          ? (await dao.getAllBooks()).where(item.accepts).singleOrNull
          : null;
      if (!mounted ||
          ref.read(booksDaoProvider) != dao ||
          !identical(await inbox.forShelf(owner), item) ||
          !mounted ||
          ref.read(activeProfileProvider) != owner ||
          ModalRoute.of(context)?.isCurrent == false) {
        return;
      }
      final token = ScanCancelToken(preview: ref.read(aiClientProvider));
      final service = ref.read(scanImportServiceProvider);
      final paths = await _preview(
        item.paths,
        append: target,
        missing: item.append && target == null,
      );
      if (!mounted ||
          paths == null ||
          paths.isEmpty ||
          ref.read(activeProfileProvider) != owner) {
        return;
      }
      await _runScanImport(
        paths,
        service,
        token,
        append: target,
        onSaved: () {
          if (inbox.consume(item, owner) && mounted) {
            ref.invalidate(recoveredPhotosProvider);
          }
        },
      );
    } catch (_) {
      _showFailure(LingferShelfStrings.recoveredRetry);
    } finally {
      if (mounted) setState(() => _isBusy = false);
    }
  }

  void _progress(int done, int total) {
    if (mounted) {
      setState(() => _scanProgressText = LingferShelfStrings.scan(done, total));
    }
  }

  Future<void> _runScanImport(
    List<String> imagePaths,
    ScanImportService service,
    ScanCancelToken token, {
    Book? append,
    VoidCallback? onSaved,
  }) async {
    if (ref.read(scanImportServiceProvider) != service) {
      _showFailure(LingferShelfStrings.scanChanged);
      return;
    }
    _revealStatus();
    _scanCancelToken = token;
    _progress(0, imagePaths.length);
    var declined = false;
    Future<bool> confirm(List<int> missing, int readable) async {
      if (!mounted || token.isCancelled) return false;
      declined = !await confirmPartialScan(context, missing, readable);
      return !declined;
    }

    try {
      if (append != null) {
        final added = await service.appendPages(
          bookId: append.id,
          expected: append,
          imagePaths: imagePaths,
          cancelToken: token,
          confirmPartial: confirm,
          onProgress: _progress,
        );
        if (added == null) {
          if (!declined && !token.isCancelled) {
            _showFailure(LingferShelfStrings.appendLost);
          }
          return;
        }
        onSaved?.call();
        if (mounted) _showAppended(append, added);
        return;
      }
      final bookId = await service.importImagesAsBook(
        imagePaths: imagePaths,
        title: LingferShelfStrings.scanTitle(DateTime.now()),
        cancelToken: token,
        confirmPartial: confirm,
        onProgress: _progress,
      );
      if (bookId != null) {
        onSaved?.call();
        if (mounted &&
            ModalRoute.of(context)?.isCurrent != false &&
            TickerMode.valuesOf(context).enabled) {
          context.push(LingferRoutes.readerPath(bookId));
        }
      }
    } on LingferError catch (err) {
      _showFailure(err.userMessage);
    } catch (_) {
      _showFailure(LingferShelfStrings.scanFailed);
    } finally {
      if (mounted) {
        setState(() {
          _scanProgressText = null;
          _scanCancelToken = null;
        });
      }
    }
  }

  void _showAppended(Book book, AppendedScan added) {
    ScaffoldMessenger.maybeOf(context)?.showSnackBar(
      SnackBar(
        content: Text(LingferShelfStrings.appended(added.pages)),
        action: SnackBarAction(
          label: LingferShelfStrings.appendView,
          onPressed: () {
            if (mounted) {
              context.push(
                LingferRoutes.readerPath(
                  book.id,
                  paragraphId: added.firstParagraphId,
                ),
              );
            }
          },
        ),
      ),
    );
  }
}
