import 'dart:ui';

import 'package:flutter/foundation.dart';

import 'pdf_locate.dart';
import 'pdf_probe_models.dart';
import 'pdf_restore.dart';

/// Offline selection session.
///
/// An untagged clear has no SDK source label. It drops an undecided snapshot
/// and does not remove a committed anchor. A later non-empty callback is a
/// new attempt. Explicit [dismissAnchor] is the user close.
class PdfProbeSession extends ChangeNotifier {
  static int _nextOpenInstanceId = 0;

  PdfProbeSession() : openInstanceId = ++_nextOpenInstanceId;

  final int openInstanceId;
  PdfSelectionSnapshot? frozenSnapshot;
  int snapshotSeq = 0;
  int _appliedSeq = 0;
  int selectionGeneration = 0;
  int minValidSelectionGeneration = 0;
  int _annotationGeneration = 0;
  int _dispatchedAnnotationGeneration = 0;
  int annotationApplications = 0;
  int _leaveGeneration = 0;
  int _restoredLeaveGeneration = 0;
  int restoreGeneration = 0;

  LocateDecision? decision;
  PdfAnchor? anchor;
  MemoryAnnotation? annotation;
  bool nativeCleared = false;
  PdfViewport? viewportAtSelection;
  PdfLeaveRecord? leaveRecord;
  RestoreVerdict? reopenVerdict;

  /// True after a page change and before the first restore of the current leave.
  /// A new [leave] clears it. Width and height staying the same does not.
  bool pageMovedBeforeRestore = false;

  void onCallback(
    PdfSelectionSnapshot incoming, {
    required PdfViewport viewportNow,
  }) {
    if (incoming.isUntaggedClear) {
      nativeCleared = true;
      if (snapshotSeq > _appliedSeq) {
        frozenSnapshot = null;
        _appliedSeq = snapshotSeq;
      }
      notifyListeners();
      return;
    }
    selectionGeneration += 1;
    minValidSelectionGeneration = selectionGeneration;
    snapshotSeq += 1;
    frozenSnapshot = incoming.copy();
    viewportAtSelection = viewportNow;
    nativeCleared = false;
    reopenVerdict = null;
    notifyListeners();
  }

  void applyPending() {
    if (snapshotSeq == 0 || _appliedSeq == snapshotSeq) return;
    final snapshot = frozenSnapshot;
    _appliedSeq = snapshotSeq;
    reopenVerdict = null;
    if (snapshot == null || snapshot.isUntaggedClear) {
      notifyListeners();
      return;
    }
    final next = locateSelection(snapshot);
    decision = next;
    if (next is LocateCommitted) {
      anchor = next.anchor;
      _annotationGeneration += 1;
      _dispatchAnnotation(
        MemoryAnnotation(
          generation: _annotationGeneration,
          pageNumber: next.anchor.pageNumber,
          lineBounds: List<Rect>.unmodifiable(
            next.anchor.lines.map((line) => line.bounds),
          ),
        ),
      );
    } else {
      anchor = null;
      annotation = null;
    }
    notifyListeners();
  }

  PdfLeaveRecord leave(PdfViewport viewportNow) {
    final current = decision;
    final pending = snapshotSeq > _appliedSeq;
    _leaveGeneration += 1;
    pageMovedBeforeRestore = false;
    final record = PdfLeaveRecord(
      openInstanceId: openInstanceId,
      selectionGeneration: selectionGeneration,
      leaveGeneration: _leaveGeneration,
      viewport: viewportNow,
      anchor: pending ? null : anchor,
      annotation: pending ? null : annotation,
      failure: pending
          ? null
          : (current is LocateRejected ? current.failure : null),
      pendingUnsettled: pending,
    );
    leaveRecord = record;
    notifyListeners();
    return record;
  }

  /// Returns false when [record] belongs to another open instance, is older
  /// than the current selection or leave, was already restored, or was saved
  /// while a callback was still undecided. None of those install state.
  bool reopen(PdfLeaveRecord record, {ReadbackObservation? observation}) {
    if (record.openInstanceId != openInstanceId ||
        record.pendingUnsettled ||
        record.selectionGeneration < minValidSelectionGeneration ||
        record.leaveGeneration != _leaveGeneration ||
        record.leaveGeneration == _restoredLeaveGeneration) {
      return false;
    }
    _restoredLeaveGeneration = record.leaveGeneration;
    restoreGeneration += 1;
    frozenSnapshot = null;
    _appliedSeq = snapshotSeq;
    nativeCleared = false;
    viewportAtSelection = null;
    final seen =
        observation ?? ReadbackObservation.unknownMatchingGeometry(record);
    reopenVerdict = classifyRestore(record, seen);
    leaveRecord = record;
    anchor = record.anchor;
    decision = record.failure == null
        ? (record.anchor == null ? null : LocateCommitted(record.anchor!))
        : LocateRejected(record.failure!);
    if (record.annotation == null) {
      annotation = null;
    } else {
      _dispatchAnnotation(record.annotation!);
    }
    notifyListeners();
    return true;
  }

  /// Why [reopen] would refuse this [record], or null if it would accept.
  String? describeReopenRejection(PdfLeaveRecord record) {
    if (record.openInstanceId != openInstanceId) {
      return '不是当前打开实例的离开记录';
    }
    if (record.pendingUnsettled) {
      return '离开时选区还没落定，不能装回';
    }
    if (record.selectionGeneration < minValidSelectionGeneration) {
      return '离开后选区已更新，这次离开不能装回当前会话';
    }
    if (record.leaveGeneration != _leaveGeneration) {
      return '不是最近一次离开记录，不能装回';
    }
    if (record.leaveGeneration == _restoredLeaveGeneration) {
      return '这次离开已经用过，不能再装回';
    }
    return null;
  }

  /// Records that the page changed while the current leave is still unrestored.
  /// An already restored leave, or no leave, does not set the flag.
  void notePageMovedBeforeRestore() {
    final record = leaveRecord;
    if (record == null || record.leaveGeneration == _restoredLeaveGeneration) {
      return;
    }
    if (pageMovedBeforeRestore) return;
    pageMovedBeforeRestore = true;
    notifyListeners();
  }

  void dropDisplayedVerdict() {
    if (reopenVerdict == null) return;
    reopenVerdict = null;
    notifyListeners();
  }

  void dismissAnchor() {
    selectionGeneration += 1;
    minValidSelectionGeneration = selectionGeneration;
    frozenSnapshot = null;
    _appliedSeq = snapshotSeq;
    anchor = null;
    annotation = null;
    decision = null;
    reopenVerdict = null;
    nativeCleared = false;
    viewportAtSelection = null;
    notifyListeners();
  }

  void _dispatchAnnotation(MemoryAnnotation next) {
    annotation = next;
    if (next.generation <= _dispatchedAnnotationGeneration) return;
    _dispatchedAnnotationGeneration = next.generation;
    annotationApplications += 1;
  }
}
