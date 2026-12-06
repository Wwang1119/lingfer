import '../../../app/strings.dart';
import '../../../core/db/app_database.dart';
import '../../library/ui/bookshelf_sheets.dart' show isCuratedCatalogBook;

/// Three reader identities defined in `docs/v2_5_detailed_plan.md` Sections 1–3.
enum ReadingMode {
  study,
  reading,
  parallel;

  String get storageKey => name;

  String get labelZh {
    switch (this) {
      case ReadingMode.study:
        return LingferStrings.modeStudy;
      case ReadingMode.reading:
        return LingferStrings.modeReading;
      case ReadingMode.parallel:
        return LingferStrings.modeParallel;
    }
  }

  static ReadingMode? tryParse(String? raw) {
    if (raw == null || raw.isEmpty) return null;
    for (final m in ReadingMode.values) {
      if (m.name == raw) return m;
    }
    return null;
  }

  /// Resolves the active [ReadingMode] for [book] (`Section 3.2`):
  /// 1. Explicit per-book `book.readingMode` wins once set by user.
  /// 2. User's optional Settings override (`newBookDefaultMode`) if non-auto.
  /// 3. Derived from `sourceType`: curated `catalog` -> `study`, all imports -> `reading`.
  static ReadingMode resolveForBook(
    Book book, {
    ReadingMode? newBookDefaultOverride,
  }) {
    final explicit = tryParse(book.readingMode);
    if (explicit != null) return explicit;
    if (newBookDefaultOverride != null) return newBookDefaultOverride;
    if (isCuratedCatalogBook(book)) {
      return ReadingMode.study;
    }
    return ReadingMode.reading;
  }

  /// Whether ultra-syllabus + revisit word marks (soft tint / underline) render.
  bool get showWordMarks => this != ReadingMode.parallel;

  /// Default per-book inline Chinese ruby state (`Section 3.1` & `Law 4`).
  bool get defaultShowInlineZh => this == ReadingMode.study;

  /// Resolves per-book inline Chinese visibility (`Section 3.2` & `Law 4`).
  /// Always `false` in `parallel` mode (and ignored on native PDF per `Law 1`).
  bool resolveShowInlineZh(bool? storedPerBook) {
    if (this == ReadingMode.parallel) return false;
    return storedPerBook ?? defaultShowInlineZh;
  }

  /// Point-word lookup card puts dictionary first in `study`, contextual sense first otherwise.
  bool get dictionaryFirstInLookup => this == ReadingMode.study;

  /// Long-pressing a paragraph opens menu in `study`, or jumps straight to drawer in `reading`/`parallel`.
  bool get longPressOpensDirectDrawer => this != ReadingMode.study;

  /// Due review badge is hidden in `parallel` mode (`Section 3.1`).
  bool get showReviewBadge => this != ReadingMode.parallel;
}
