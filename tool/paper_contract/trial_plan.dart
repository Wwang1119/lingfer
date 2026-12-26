// D1c/D1d offline experiment. No HTTP transport, credentials or app entry point.
import 'dart:convert';

import 'package:lingfer/core/db/app_database.dart';
import 'package:lingfer/features/paper_guide/domain/paper_index.dart';
import 'package:lingfer/features/paper_guide/domain/paper_signals.dart';

typedef TrialFact = ({PaperTopic topic, PaperSourceLine source});
typedef JsonObject = Map<String, dynamic>;

class TrialLimit implements Exception {
  const TrialLimit();
}

class TrialBatch {
  const TrialBatch(this.section, this.wire, this.lines);
  final int section;
  final String wire;
  final Map<String, PaperSourceLine> lines;

  /// A reply can only select whole supplied sentences. Neither free-form
  /// claims nor references from another batch are accepted as evidence.
  List<TrialFact> validate(String raw, {bool cached = false}) {
    if (raw.length > 32768 || utf8.encode(raw).length > 32768) {
      throw const FormatException();
    }
    final reply = jsonDecode(raw);
    if (reply is! List || reply.length > 24) throw const FormatException();
    final facts = <TrialFact>[];
    for (final row in reply) {
      if (row is! JsonObject ||
          row.length != (cached ? 2 : 3) ||
          row['id'] is! String ||
          row['role'] is! String) {
        throw const FormatException();
      }
      final line = lines[row['id']];
      final topic = PaperTopic.values
          .where((it) => it.name == row['role'])
          .firstOrNull;
      if (line == null ||
          topic == null ||
          !cached && row['quote'] != line.text) {
        throw const FormatException();
      }
      facts.add((topic: topic, source: line));
    }
    return facts;
  }

  String references(List<TrialFact> facts) => jsonEncode([
    for (final fact in facts)
      {
        'role': fact.topic.name,
        'id': lines.keys.firstWhere((k) => identical(lines[k], fact.source)),
      },
  ]);
}

class TrialPlan {
  const TrialPlan._(this.id, this.index, this.batches, this.bytes);
  final String id;
  final PaperIndex index;
  final List<TrialBatch> batches;
  final int bytes;

  static Future<TrialPlan> prepare({
    required AppDatabase db,
    required PaperIndex index,
    Set<int>? sections,
    String model = 'fixture-v1',
    String template = 'verbatim-v1',
    String language = 'zh',
    int maxBytes = 8192,
    int maxTotalBytes = 512 * 1024,
    int maxBatches = 96,
    bool Function()? cancelled,
  }) async {
    if (maxBytes < 256 ||
        maxBytes > 8192 ||
        maxTotalBytes > 512 * 1024 ||
        maxBatches > 96 ||
        maxBatches < 1) {
      throw const TrialLimit();
    }
    final scope = index.select(sections);
    if (scope.sections.isEmpty) throw const TrialLimit();
    final id = paperDigest(
      jsonEncode([
        index.edition.id,
        index.edition.imported,
        index.version,
        scope.sections.map((s) => s.index).toList(),
        model,
        template,
        language,
        maxBytes,
      ]),
    );
    final batches = <TrialBatch>[];
    var total = 0;

    void check() {
      if (cancelled?.call() == true) throw const PaperScanCancelled();
    }

    check();
    if (!index.edition.matches(await db.booksDao.getBookById(index.edition.id))) {
      throw const PaperChanged();
    }
    for (final section in scope.sections) {
      // Do not join two sections merely to fill the last request.
      final units = <JsonObject>[];
      final sources = <String, PaperSourceLine>{};
      final envelope = {
        'instruction': 'select_original_sentences_only',
        'language': language,
        'content': units,
      };
      final base = utf8.encode(jsonEncode(envelope)).length;
      var used = base;
      void flush() {
        if (units.isEmpty) return;
        final wire = jsonEncode(envelope);
        if (utf8.encode(wire).length != used ||
            used > maxBytes ||
            total + used > maxTotalBytes ||
            batches.length >= maxBatches) {
          throw const TrialLimit();
        }
        batches.add(TrialBatch(section.index, wire, Map.unmodifiable(sources)));
        total += used;
        units.clear();
        sources.clear();
        used = base;
      }

      for (final anchor in section.anchors) {
        check();
        if (anchor.length > maxTotalBytes) throw const TrialLimit();
        final p = await db.readerDao.getParagraphById(anchor.id);
        if (!anchor.matches(p)) throw const PaperChanged();
        for (final range in PaperSignals.sentences(p!.content)) {
          final key = 'p${anchor.index}-${range.start}';
          final unit = {'id': key, 'text': range.sentence};
          final size = utf8.encode(jsonEncode(unit)).length;
          if (size + base > maxBytes) throw const TrialLimit();
          if (used + size + (units.isEmpty ? 0 : 1) > maxBytes) flush();
          used += size + (units.isEmpty ? 0 : 1);
          units.add(unit);
          sources[key] = PaperSourceLine(anchor, range.start, range.sentence);
        }
      }
      flush();
    }
    check();
    if (batches.isEmpty) throw const TrialLimit();
    return TrialPlan._(id, index, List.unmodifiable(batches), total);
  }
}
