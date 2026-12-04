import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:lingfer/pdf_probe/pdf_host_lifecycle.dart';
import 'package:lingfer/pdf_probe/pdf_probe_models.dart';
import 'package:lingfer/pdf_probe/pdf_probe_session.dart';

void main() {
  late PdfProbeSession session;
  var applied = 0;

  PdfViewport portrait({double scrollX = 0, double scrollY = 0}) {
    return PdfViewport(
      zoom: 1,
      scrollX: scrollX,
      scrollY: scrollY,
      width: 390,
      height: 844,
      orientation: PdfOrientation.portrait,
    );
  }

  PdfViewport landscape() {
    return const PdfViewport(
      zoom: 1,
      scrollX: 0,
      scrollY: 0,
      width: 844,
      height: 390,
      orientation: PdfOrientation.landscape,
    );
  }

  setUp(() {
    session = PdfProbeSession();
    applied = 0;
  });

  test('background records a zero offset and does not restore', () {
    final effect = applyPdfHostSignal(
      session: session,
      signal: PdfHostSignal.background,
      current: portrait(),
    );
    expect(effect.recordedLeave, isTrue);
    expect(effect.appliedOffset, isFalse);
    expect(effect.verdict, isNull);
    expect(session.leaveRecord?.viewport.scrollX, 0);
    expect(session.leaveRecord?.viewport.scrollY, 0);
  });

  test('foreground after rotation does not apply the old offset', () {
    applyPdfHostSignal(
      session: session,
      signal: PdfHostSignal.background,
      current: portrait(scrollX: 12, scrollY: 40),
    );
    final effect = applyPdfHostSignal(
      session: session,
      signal: PdfHostSignal.foreground,
      current: landscape(),
      applyOffset: (_) => applied += 1,
    );
    expect(applied, 0);
    expect(effect.appliedOffset, isFalse);
    expect(effect.verdict, RestoreVerdict.unverified);
    expect(effect.verdict, isNot(RestoreVerdict.selectionRestored));
  });

  test('a later selection blocks the background leave', () {
    session.onCallback(_column('Same sentence'), viewportNow: portrait());
    session.applyPending();
    applyPdfHostSignal(
      session: session,
      signal: PdfHostSignal.background,
      current: portrait(),
    );
    final backgroundLeave = session.leaveRecord!;
    session.onCallback(_column('Same sentence'), viewportNow: portrait());
    session.applyPending();
    final effect = applyPdfHostSignal(
      session: session,
      signal: PdfHostSignal.foreground,
      current: portrait(),
      applyOffset: (_) => applied += 1,
    );
    expect(effect.reopened, isFalse);
    expect(applied, 0);
    expect(session.reopen(backgroundLeave), isFalse);
    expect(
      session.annotation?.generation,
      isNot(backgroundLeave.annotation?.generation),
    );
  });

  test('page and metrics changes drop a displayed verdict', () {
    applyPdfHostSignal(
      session: session,
      signal: PdfHostSignal.background,
      current: portrait(),
    );
    applyPdfHostSignal(
      session: session,
      signal: PdfHostSignal.foreground,
      current: portrait(),
    );
    expect(session.reopenVerdict, RestoreVerdict.unverified);
    applyPdfHostSignal(
      session: session,
      signal: PdfHostSignal.pageChanged,
      current: portrait(),
    );
    expect(session.reopenVerdict, isNull);
    applyPdfHostSignal(
      session: session,
      signal: PdfHostSignal.foreground,
      current: portrait(),
    );
    applyPdfHostSignal(
      session: session,
      signal: PdfHostSignal.metricsChanged,
      current: landscape(),
    );
    expect(session.reopenVerdict, isNull);
  });

  test('a page change before restore does not jump to the saved scroll', () {
    applyPdfHostSignal(
      session: session,
      signal: PdfHostSignal.background,
      current: portrait(scrollX: 12, scrollY: 40),
    );
    applyPdfHostSignal(
      session: session,
      signal: PdfHostSignal.pageChanged,
      current: portrait(scrollX: 12, scrollY: 40),
    );
    expect(session.pageMovedBeforeRestore, isTrue);
    expect(session.leaveRecord, isNotNull);
    final effect = applyPdfHostSignal(
      session: session,
      signal: PdfHostSignal.foreground,
      current: portrait(scrollX: 12, scrollY: 40),
      applyOffset: (_) => applied += 1,
    );
    expect(applied, 0);
    expect(effect.appliedOffset, isFalse);
    expect(effect.verdict, isNot(RestoreVerdict.selectionRestored));
    expect(
      savedScrollMayBeApplied(
        leave: session.leaveRecord!.viewport,
        observation: ReadbackObservation.unknownMatchingGeometry(
          session.leaveRecord!,
        ),
        pageMovedBeforeRestore: true,
      ),
      isFalse,
    );
  });

  test('a zero scroll stays legal until a page change blocks the jump', () {
    applyPdfHostSignal(
      session: session,
      signal: PdfHostSignal.background,
      current: portrait(),
    );
    final kept = applyPdfHostSignal(
      session: session,
      signal: PdfHostSignal.foreground,
      current: portrait(),
      applyOffset: (plan) {
        applied += 1;
        expect(plan.initialScrollX, 0);
        expect(plan.initialScrollY, 0);
      },
    );
    expect(applied, 1);
    expect(kept.appliedOffset, isTrue);
    expect(kept.verdict, isNot(RestoreVerdict.selectionRestored));

    session = PdfProbeSession();
    applied = 0;
    applyPdfHostSignal(
      session: session,
      signal: PdfHostSignal.background,
      current: portrait(),
    );
    applyPdfHostSignal(
      session: session,
      signal: PdfHostSignal.pageChanged,
      current: portrait(),
    );
    final blocked = applyPdfHostSignal(
      session: session,
      signal: PdfHostSignal.foreground,
      current: portrait(),
      applyOffset: (_) => applied += 1,
    );
    expect(applied, 0);
    expect(blocked.appliedOffset, isFalse);
    expect(blocked.verdict, isNot(RestoreVerdict.selectionRestored));
  });

  test('a later leave clears a page change from the previous leave', () {
    applyPdfHostSignal(
      session: session,
      signal: PdfHostSignal.background,
      current: portrait(scrollX: 12, scrollY: 40),
    );
    applyPdfHostSignal(
      session: session,
      signal: PdfHostSignal.pageChanged,
      current: portrait(),
    );
    applyPdfHostSignal(
      session: session,
      signal: PdfHostSignal.background,
      current: portrait(scrollX: 3, scrollY: 0),
    );
    expect(session.pageMovedBeforeRestore, isFalse);
    final effect = applyPdfHostSignal(
      session: session,
      signal: PdfHostSignal.foreground,
      current: portrait(scrollX: 3, scrollY: 0),
      applyOffset: (plan) {
        applied += 1;
        expect(plan.initialScrollX, 3);
        expect(plan.initialScrollY, 0);
      },
    );
    expect(applied, 1);
    expect(effect.appliedOffset, isTrue);
    expect(effect.verdict, isNot(RestoreVerdict.selectionRestored));
  });

  test('manual reopen does not jump when the leave is rejected', () {
    applyPdfHostSignal(
      session: session,
      signal: PdfHostSignal.background,
      current: portrait(),
    );
    final first = decideManualReopen(session: session, current: portrait());
    expect(first.appliedOffset, isTrue);
    expect(first.plan?.initialScrollX, 0);
    expect(first.plan?.initialScrollY, 0);
    expect(first.verdict, isNot(RestoreVerdict.selectionRestored));
    final second = decideManualReopen(
      session: session,
      current: portrait(scrollX: 12, scrollY: 40),
    );
    expect(second.reopened, isFalse);
    expect(second.appliedOffset, isFalse);
    expect(second.plan, isNull);
    expect(second.verdict, isNot(RestoreVerdict.selectionRestored));
  });

  test(
    'continuous scroll that changes the observed page still restores the leave offset',
    () {
      applyPdfHostSignal(
        session: session,
        signal: PdfHostSignal.background,
        current: portrait(),
      );
      final observation = noteViewerPageObservation(
        session: session,
        continuousLayout: true,
        current: portrait(scrollY: 520),
      );
      expect(observation, isNull);
      expect(session.pageMovedBeforeRestore, isFalse);
      final effect = decideManualReopen(
        session: session,
        current: portrait(scrollY: 520),
      );
      expect(effect.appliedOffset, isTrue);
      expect(effect.plan?.initialScrollX, 0);
      expect(effect.plan?.initialScrollY, 0);
      expect(effect.verdict, RestoreVerdict.unverified);
      expect(effect.verdict, isNot(RestoreVerdict.selectionRestored));
    },
  );

  test('a single-page turn still blocks the saved offset', () {
    applyPdfHostSignal(
      session: session,
      signal: PdfHostSignal.background,
      current: portrait(),
    );
    final observation = noteViewerPageObservation(
      session: session,
      continuousLayout: false,
      current: portrait(scrollY: 520),
    );
    expect(observation, isNotNull);
    expect(session.pageMovedBeforeRestore, isTrue);
    final effect = decideManualReopen(
      session: session,
      current: portrait(scrollY: 520),
    );
    expect(effect.appliedOffset, isFalse);
    expect(effect.plan, isNull);
    expect(effect.verdict, isNot(RestoreVerdict.selectionRestored));
  });

  test('manual reopen does not jump after a page change', () {
    applyPdfHostSignal(
      session: session,
      signal: PdfHostSignal.background,
      current: portrait(scrollX: 12, scrollY: 40),
    );
    applyPdfHostSignal(
      session: session,
      signal: PdfHostSignal.pageChanged,
      current: portrait(),
    );
    final effect = decideManualReopen(session: session, current: portrait());
    expect(effect.reopened, isTrue);
    expect(effect.appliedOffset, isFalse);
    expect(effect.plan, isNull);
    expect(effect.verdict, isNot(RestoreVerdict.selectionRestored));
  });
}

PdfSelectionSnapshot _column(String text) {
  return PdfSelectionSnapshot(
    selectedText: text,
    globalSelectedRegion: const Rect.fromLTWH(0, 0, 10, 10),
    controllerPageNumber: 1,
    lines: [
      PdfLineSnapshot(
        pageNumber: 2,
        text: text,
        bounds: const Rect.fromLTWH(10, 20, 120, 12),
        pageSize: const Size(200, 400),
      ),
    ],
    evidence: PageEvidenceKind.externalFixture,
    fileHash: 'hash-h',
  );
}
