import '../../../app/strings.dart';
import '../../../core/db/app_database.dart';
import '../../../core/db/notebook_rows.dart';
import '../../../core/db/tables.dart';

String foldNotebookQuery(String input) => input
    .trim()
    .toLowerCase()
    .replaceAll('’', "'")
    .replaceAll('‑', '-')
    .replaceAll('‐', '-');

String? _sourceKey(String id, String title) {
  if (id.trim().isNotEmpty) return id.trim();
  if (title.trim().isNotEmpty) return 'title:${title.trim()}';
  return null;
}

class VocabSourceBucket {
  const VocabSourceBucket({
    required this.sourceKey,
    required this.title,
    required this.learningCount,
    required this.dueCount,
    required this.totalCount,
  });
  final String sourceKey;
  final String title;
  final int learningCount;
  final int dueCount;
  final int totalCount;
}

class NotebookMatch {
  const NotebookMatch(this.row, this.contextCount, this.excerpt);
  final String? excerpt;
  final NotebookRow row;
  final int contextCount;
  bool get isMastered => row.status == VocabStatus.mastered;
  String get displayTitle => row.title.isNotEmpty
      ? row.title
      : row.bookId.isEmpty
      ? LingferVocabStrings.localExample
      : LingferStrings.deletedBookPlaceholder;
}

class NotebookResults {
  const NotebookResults(this.saved, this.known);
  final List<NotebookMatch> saved;
  final List<VocabProfile> known;
  int get count => saved.length + known.length;
}

class _Source {
  String title = '';
  int total = 0, learning = 0, due = 0;
  void add(String name, {bool studying = false, bool ready = false}) {
    if (title.isEmpty && name.trim().isNotEmpty) title = name.trim();
    total++;
    if (studying) learning++;
    if (ready) due++;
  }
}

/// One row per word on screen. The first matching usage is selected without
/// changing the saved primary example, even for homographs from several books.
class VocabNotebook {
  VocabNotebook(NotebookSnapshot snapshot) : known = snapshot.known {
    for (final row in snapshot.rows) {
      if (_cards.isEmpty || _cards.last.first.id != row.id) {
        _cards.add([]);
        if (row.status == VocabStatus.learning) _learning++;
      }
      _cards.last.add(row);
    }
  }

  final List<List<NotebookRow>> _cards = [];
  final List<VocabProfile> known;
  int _learning = 0;
  int get learningCount => _learning;
  int get masteredCount => _cards.length - _learning + known.length;

  List<VocabSourceBucket> sources(DateTime asOf) {
    final counts = <String, _Source>{};
    for (final usages in _cards) {
      final seen = <String>{};
      for (final row in usages) {
        final key = _sourceKey(row.bookId, row.title);
        if (key == null || !seen.add(key)) continue;
        final studying = row.status == VocabStatus.learning;
        (counts[key] ??= _Source()).add(
          row.title,
          studying: studying,
          ready: studying && row.due?.isAfter(asOf) != true,
        );
      }
    }
    for (final profile in known) {
      final key = _sourceKey(profile.lastBookId, profile.lastBookTitle);
      if (key != null) (counts[key] ??= _Source()).add(profile.lastBookTitle);
    }
    final buckets = [
      for (final entry in counts.entries)
        VocabSourceBucket(
          sourceKey: entry.key,
          title: entry.value.title.isEmpty
              ? LingferStrings.deletedBookPlaceholder
              : entry.value.title,
          learningCount: entry.value.learning,
          dueCount: entry.value.due,
          totalCount: entry.value.total,
        ),
    ];
    return buckets..sort((a, b) {
      final due = b.dueCount.compareTo(a.dueCount);
      if (due != 0) return due;
      final words = b.learningCount.compareTo(a.learningCount);
      if (words != 0) return words;
      final title = a.title.compareTo(b.title);
      return title != 0 ? title : a.sourceKey.compareTo(b.sourceKey);
    });
  }

  NotebookResults results({
    required bool mastered,
    String? source,
    String query = '',
    NotebookHits? hits,
  }) {
    final needle = foldNotebookQuery(query);
    final saved = <NotebookMatch>[];
    final markers = <VocabProfile>[];
    for (final usages in _cards) {
      if ((usages.first.status == VocabStatus.mastered) != mastered) continue;
      NotebookRow? selected;
      for (final row in usages) {
        if (source != null && _sourceKey(row.bookId, row.title) != source) {
          continue;
        }
        if (needle.isEmpty ||
            hits?.direct.containsKey((row.id, row.usageId)) == true) {
          selected = row;
          break;
        }
        if (hits?.dictionary.contains(row.id) == true) selected ??= row;
      }
      if (selected != null) {
        saved.add(
          NotebookMatch(
            selected,
            usages.first.usageId == null ? 0 : usages.length,
            hits?.direct[(selected.id, selected.usageId)],
          ),
        );
      }
    }
    if (mastered) {
      for (final profile in known) {
        if (source != null &&
            _sourceKey(profile.lastBookId, profile.lastBookTitle) != source) {
          continue;
        }
        if (needle.isNotEmpty &&
            ![
              profile.lemma,
              profile.surface,
              profile.lastBookTitle,
            ].any((field) => foldNotebookQuery(field).contains(needle))) {
          continue;
        }
        markers.add(profile);
      }
    }
    return NotebookResults(saved, markers);
  }
}
