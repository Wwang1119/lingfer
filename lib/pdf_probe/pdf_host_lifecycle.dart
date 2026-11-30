import 'pdf_probe_models.dart';
import 'pdf_probe_session.dart';
import 'pdf_restore.dart';

/// Signals the isolated host can see without a device.
///
/// [background] records the viewport at leave. [foreground] may read it back
/// only through the existing open-instance and leave-generation rules.
/// [metricsChanged] drops a displayed verdict. [pageChanged] marks a real
/// page turn, such as single-page navigation, so a later restore cannot jump
/// to the scroll saved at leave. A continuous-layout scroll that only changes
/// the controller's current page is not this signal.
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

/// True when a restore may jump to the scroll saved at leave.
///
/// Width, height, and orientation are the geometry check. A page change after
/// that leave and before the first restore blocks the jump even when those
/// three match. Scroll of zero is still a legal saved offset when this is true.
bool savedScrollMayBeApplied({
  required PdfViewport leave,
  required ReadbackObservation observation,
  required bool pageMovedBeforeRestore,
}) {
  return !pageMovedBeforeRestore && !geometryChanged(leave, observation);
}

/// Whether a viewer `onPageChanged` should block the scroll saved at leave.
///
/// In continuous layout that callback fires because scrolling moved which
/// page is dominant. The saved scroll is still the way back to the leave
/// viewport. A single-page turn is a different navigation and still blocks.
/// Orientation is a separate geometry check and is not decided here.
bool pageObservationBlocksSavedScroll({required bool continuousLayout}) {
  return !continuousLayout;
}

/// Applies [PdfHostSignal.pageChanged] only for a page observation that
/// invalidates the saved scroll. A continuous scroll returns null and does
/// not mark the leave.
PdfHostEffect? noteViewerPageObservation({
  required PdfProbeSession session,
  required bool continuousLayout,
  required PdfViewport current,
}) {
  if (!pageObservationBlocksSavedScroll(continuousLayout: continuousLayout)) {
    return null;
  }
  return applyPdfHostSignal(
    session: session,
    signal: PdfHostSignal.pageChanged,
    current: current,
  );
}

/// Decides what the observation host does for one lifecycle or layout signal.
///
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
      final pageMoved = session.pageMovedBeforeRestore;
      final geometry = geometryChanged(record.viewport, observation);
      final accepted = session.reopen(record, observation: observation);
      var applied = false;
      if (accepted &&
          savedScrollMayBeApplied(
            leave: record.viewport,
            observation: observation,
            pageMovedBeforeRestore: pageMoved,
          )) {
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
        note: pageMoved
            ? '已经翻页，旧偏移不能当作回位通过'
            : geometry
            ? '方向或尺寸已变，旧偏移不能当作回位通过'
            : '回到前台，读回未验证，不是原句已恢复',
      );
    case PdfHostSignal.pageChanged:
      session.notePageMovedBeforeRestore();
      session.dropDisplayedVerdict();
      return const PdfHostEffect(
        recordedLeave: false,
        reopened: false,
        appliedOffset: false,
        verdict: null,
        note: '页面或方向已变，旧偏移不能当作回位通过',
      );
    case PdfHostSignal.metricsChanged:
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

/// Result of the manual reopen button. [appliedOffset] is true only when
/// this leave is accepted and the saved scroll is still allowed.
class ManualReopenEffect {
  const ManualReopenEffect({
    required this.hadLeave,
    required this.reopened,
    required this.appliedOffset,
    required this.plan,
    required this.verdict,
    required this.note,
  });

  final bool hadLeave;
  final bool reopened;
  final bool appliedOffset;
  final PdfRestorePlan? plan;
  final RestoreVerdict? verdict;
  final String? note;
}

/// Same token and page rules as foreground restore. A rejected reopen does
/// not receive the saved scroll, including a second tap of the same leave.
ManualReopenEffect decideManualReopen({
  required PdfProbeSession session,
  required PdfViewport current,
}) {
  final record = session.leaveRecord;
  if (record == null) {
    return const ManualReopenEffect(
      hadLeave: false,
      reopened: false,
      appliedOffset: false,
      plan: null,
      verdict: null,
      note: null,
    );
  }
  final observation = _readback(current, record);
  final pageMoved = session.pageMovedBeforeRestore;
  final geometry = geometryChanged(record.viewport, observation);
  final mayApply = savedScrollMayBeApplied(
    leave: record.viewport,
    observation: observation,
    pageMovedBeforeRestore: pageMoved,
  );
  final plan = mayApply ? planRestore(record) : null;
  if (mayApply && plan == null) {
    return const ManualReopenEffect(
      hadLeave: true,
      reopened: false,
      appliedOffset: false,
      plan: null,
      verdict: null,
      note: '没有有效恢复计划',
    );
  }
  final accepted = session.reopen(record, observation: observation);
  return ManualReopenEffect(
    hadLeave: true,
    reopened: accepted,
    appliedOffset: accepted && plan != null,
    plan: accepted ? plan : null,
    verdict: session.reopenVerdict,
    note: !accepted
        ? (session.describeReopenRejection(record) ?? '这次离开不能装回当前会话')
        : pageMoved
        ? '已经翻页，旧偏移不能当作回位通过'
        : geometry
        ? '方向或尺寸已变，旧偏移不能当作回位通过'
        : null,
  );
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
