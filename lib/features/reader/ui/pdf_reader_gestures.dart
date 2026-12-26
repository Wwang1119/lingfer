part of 'pdf_native_reader_view.dart';

extension _PdfReaderGestures on _PdfNativeReaderViewState {
  void _onDocScaleStart(ScaleStartDetails d) {
    if (_scrollCtrl.hasClients) _scrollCtrl.jumpTo(_scrollCtrl.offset);
    _zoom.pinchBaseScale = _zoom.scale;
    _maxGesturePointers = d.pointerCount;
  }

  void _onDocScaleUpdate(ScaleUpdateDetails d) {
    if (d.pointerCount > _maxGesturePointers) {
      _maxGesturePointers = d.pointerCount;
    }
    if (_draggingSelection || _zoom.baseHeights.isEmpty) return;

    if (d.pointerCount >= 2 || (d.scale - 1.0).abs() > 0.004) {
      if (widget.toolbarVisible) widget.onDismissToolbar?.call();
      final nextScroll = _zoom.applyPinchUpdate(
        gestureScale: d.scale,
        focal: d.localFocalPoint,
        focalDelta: d.focalPointDelta,
        currentScrollOffset: _scrollCtrl.hasClients ? _scrollCtrl.offset : 0.0,
      );
      widget.zoomBridge?.reportLiveScale(_zoom.scale);
      _update(() {});
      if (_scrollCtrl.hasClients) _scrollCtrl.jumpTo(nextScroll);
      return;
    }

    if (_scrollCtrl.hasClients && d.focalPointDelta.dy != 0) {
      final nextY = (_scrollCtrl.offset - d.focalPointDelta.dy).clamp(
        0.0,
        _zoom.computedMaxScroll(),
      );
      if ((nextY - _scrollCtrl.offset).abs() > 0.1) _scrollCtrl.jumpTo(nextY);
    }
    if (_zoom.canPanHorizontally && d.focalPointDelta.dx != 0) {
      final nextX = _zoom.clampPanX(_zoom.panX + d.focalPointDelta.dx);
      if ((nextX - _zoom.panX).abs() > 0.1) _update(() => _zoom.panX = nextX);
    }
  }

  void _onDocScaleEnd(ScaleEndDetails d) {
    final canFling = !_draggingSelection && _maxGesturePointers <= 1;
    _maxGesturePointers = 1;
    if (!canFling || !_scrollCtrl.hasClients) return;
    final fling = _zoom.computeFling(
      currentOffset: _scrollCtrl.offset,
      velocityY: d.velocity.pixelsPerSecond.dy,
    );
    if (fling != null) {
      _scrollCtrl.animateTo(
        fling.target,
        duration: fling.duration,
        curve: Curves.decelerate,
      );
    }
  }

  void _handleBackgroundTap() {
    if (_activeSelectionClearer != null) {
      _activeSelectionClearer!.call();
      return;
    }
    if (_selectedPage != null || _selectedWordIdx != null) {
      _update(() {
        _selectedPage = null;
        _selectedWordIdx = null;
      });
    }
    widget.onCenterTap();
  }

  void _handlePageDoubleTap(int pageIdx, Offset localInScaledPage) {
    if (_zoom.baseHeights.isEmpty) return;
    final nextScroll = _zoom.applyDoubleTap(
      pageIdx: pageIdx,
      localInScaledPage: localInScaledPage,
      currentScrollOffset: _scrollCtrl.hasClients ? _scrollCtrl.offset : 0.0,
    );
    widget.zoomBridge?.reportLiveScale(_zoom.scale);
    _update(() {});
    if (_scrollCtrl.hasClients) _scrollCtrl.jumpTo(nextScroll);
  }

  void _handleExternalScaleRequest(double targetScale) {
    if (!mounted) return;
    final nextScroll = _zoom.applyExplicitScale(
      targetScale: targetScale,
      currentScrollOffset: _scrollCtrl.hasClients ? _scrollCtrl.offset : 0.0,
    );
    _update(() {});
    if (_scrollCtrl.hasClients && _zoom.baseHeights.isNotEmpty) {
      _scrollCtrl.jumpTo(nextScroll);
    }
  }
}
