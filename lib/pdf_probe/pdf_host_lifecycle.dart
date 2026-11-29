import 'pdf_probe_models.dart';
import 'pdf_probe_session.dart';
import 'pdf_restore.dart';

/// Signals the isolated host can see without a device.
///
/// [background] records the viewport at leave. [foreground] may read it back
/// only through the existing open-instance and leave-generation rules.
/// [metricsChanged] and [pageChanged] drop a displayed verdict so an old
/// offset is not left on screen as a pass.
enum PdfHostSignal { background, foreground, metricsChanged, pageChanged }

class PdfHostEffect {
  const PdfHostEffect({
    required this.recordedLeave,
    required this.reopened,
    required this.appliedOffset,
    required this.verdict,
    required this.note,
  });

  final bool recordedLeave;
  final bool reopened;
  final bool appliedOffset;
  final RestoreVerdict? verdict;
  final String note;
}

/// Decides what the observation host does for one lifecycle or layout signal.
///
/// A changed width, height, or orientation does not receive the saved offset.
/// The result is never [RestoreVerdict.selectionRestored]: the observation
/// has no sentence, glyph, or occlusion evidence.
PdfHostEffect applyPdfHostSignal({
  required PdfProbeSession session,
  required PdfHostSignal signal,
  required PdfViewport current,
  void Function(PdfRestorePlan plan)? applyOffset,
}) {
  switch (signal) {
    case PdfHostSignal.background:
      if (!current.isLegal) {
        return const PdfHostEffect(
          recordedLeave: false,
          reopened: false,
          appliedOffset: false,
          verdict: null,
          note: '当前视野不是有限正值，没有记录离开',
        );
      }
      session.leave(current);
      session.dropDisplayedVerdict();
      return const PdfHostEffect(
        recordedLeave: true,
        reopened: false,
        appliedOffset: false,
        verdict: null,
        note: '已按离开时视野记录，未当作回位通过',
      );
    case PdfHostSignal.foreground:
      final record = session.leaveRecord;
      if (record == null) {
        return const PdfHostEffect(
          recordedLeave: false,
          reopened: false,
          appliedOffset: false,
          verdict: null,
          note: '没有离开记录',
        );
      }
      final observation = _readback(current, record);
      final changed = geometryChanged(record.viewport, observation);
      final accepted = session.reopen(record, observation: observation);
      var applied = false;
      if (accepted && !changed) {
        final plan = planRestore(record);
        if (plan != null) {
          applyOffset?.call(plan);
          applied = true;
        }
      }
      return PdfHostEffect(
        recordedLeave: false,
        reopened: accepted,
        appliedOffset: applied,
        verdict: session.reopenVerdict,
        note: changed ? '方向或尺寸已变，旧偏移不能当作回位通过' : '回到前台，读回未验证，不是原句已恢复',
      );
    case PdfHostSignal.metricsChanged:
    case PdfHostSignal.pageChanged:
      session.dropDisplayedVerdict();
      return const PdfHostEffect(
        recordedLeave: false,
        reopened: false,
        appliedOffset: false,
        verdict: null,
        note: '页面或方向已变，旧偏移不能当作回位通过',
      );
  }
}

ReadbackObservation _readback(PdfViewport current, PdfLeaveRecord record) {
  return ReadbackObservation(
    zoom: current.zoom,
    scrollX: current.scrollX,
    scrollY: current.scrollY,
    width: current.width,
    height: current.height,
    orientation: current.orientation,
    sentenceVisible: null,
    highlightOnGlyphs: null,
    cardOccludesSentence: null,
    stableFrameCount: 0,
    source: ObservationSource.syntheticFixture,
    targetFileHash: record.anchor?.fileHash,
    targetPageNumber: record.anchor?.pageNumber,
    leaveSelectionGeneration: record.selectionGeneration,
    openInstanceId: record.openInstanceId,
    leaveGeneration: record.leaveGeneration,
  );
}
