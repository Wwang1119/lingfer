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
