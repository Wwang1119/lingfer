import 'dart:convert';

import 'package:crypto/crypto.dart';
import 'package:drift/drift.dart';

/// Deterministic paragraph ID helper: `sha1(bookId + chapterIndex + paragraphIndex)`.
abstract final class ParagraphIdGenerator {
  static String generate({
    required String bookId,
    required int chapterIndex,
    required int paragraphIndex,
  }) {
    final raw = '$bookId:$chapterIndex:$paragraphIndex';
    return sha1.convert(utf8.encode(raw)).toString();
  }
}

/// Deterministic AI cache key helper: `sha256(task + promptVersion + input)`.
abstract final class AiCacheKeyGenerator {
  static String generate({
    required String task,
    required String promptVersion,
    required String input,
  }) {
    final raw = '$task:$promptVersion:$input';
    return sha256.convert(utf8.encode(raw)).toString();
  }

  /// Stage G3 envelope cache key (`Section 5.3`):
  /// `sha256(task + promptVersion + bookId + paragraphHash + contextHash)`.
  static String forComprehension({
    required String task,
    required String promptVersion,
    required String bookId,
    required String paragraphHash,
    required String contextHash,
  }) {
    final raw = '$task:$promptVersion:$bookId:$paragraphHash:$contextHash';
    return sha256.convert(utf8.encode(raw)).toString();
  }
}

class Books extends Table {
  TextColumn get id => text()();
  TextColumn get title => text()();
  TextColumn get author => text()();
  TextColumn get sourceType => text()();
  TextColumn get filePath => text()();
  TextColumn get coverPath => text().nullable()();
  DateTimeColumn get addedAt => dateTime()();
  DateTimeColumn get lastOpenedAt => dateTime().nullable()();
  TextColumn get progressParagraphId => text().nullable()();
  RealColumn get progressPercent =>
      real().withDefault(const Constant<double>(0.0))();
  // Positions are anchored to source text, never to a screen's page number.
  IntColumn get progressOffset => integer().nullable()();
  IntColumn get progressPdfPage => integer().nullable()();
  RealColumn get progressPdfFraction => real().nullable()();
  BoolColumn get horizontalPaging => boolean().nullable()();
  TextColumn get contentHash => text().nullable()();
  TextColumn get readingMode => text().nullable()();
  BoolColumn get showInlineZh => boolean().nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

class Chapters extends Table {
  TextColumn get id => text()();
  TextColumn get bookId => text()();
  IntColumn get index => integer()();
  TextColumn get title => text()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

class Paragraphs extends Table {
  TextColumn get id => text()();
  TextColumn get bookId => text()();
  TextColumn get chapterId => text()();
  IntColumn get index => integer()();
  TextColumn get content => text().named('text')();
  IntColumn get sourcePdfPage => integer().nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// A legacy page or chunk number is kept as evidence, not a verified text
/// offset. Its user can re-anchor it without losing the original position.
class ReadingBookmarks extends Table {
  TextColumn get id => text()();
  TextColumn get bookId => text()();
  TextColumn get paragraphId => text().nullable()();
  IntColumn get textOffset => integer().withDefault(const Constant(0))();
  IntColumn get pdfPage => integer().nullable()();
  RealColumn get pdfFraction => real().nullable()();
  TextColumn get legacyUnit => text().nullable()();
  IntColumn get legacyIndex => integer().nullable()();
  TextColumn get excerpt => text().withDefault(const Constant(''))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

class KnownWords extends Table {
  TextColumn get lemma => text()();
  DateTimeColumn get markedAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{lemma};
}

class VocabStatus {
  static const String learning = 'learning';
  static const String mastered = 'mastered';
}

/// Provenance of a vocabulary entry or example's contextual meaning (`L1.1`):
/// distinguishes dictionary sense, AI contextual inference, and user revision.
abstract final class VocabSenseSource {
  static const String none = 'none';
  static const String dictionary = 'dictionary';
  static const String ai = 'ai';
  static const String user = 'user';
}

/// Provenance of a word's mastery/learning status (`L2`):
/// distinguishes explicit user actions (`manual`), 21-day SM-2 graduation
/// (`algorithm`), and ambiguous pre-L2 legacy records (`unknown`).
abstract final class VocabStateSource {
  static const String unknown = 'unknown';
  static const String manual = 'manual';
  static const String algorithm = 'algorithm';
}

/// User or system lifecycle states tracked in [VocabProfiles] (`L2`).
abstract final class VocabProfileUserState {
  static const String none = 'none';
  static const String saved = 'saved';
  static const String known = 'known';
  static const String mastered = 'mastered';
  static const String relearning = 'relearning';
}

/// Last explicit action recorded on a [VocabProfiles] row (`L2`).
abstract final class VocabProfileAction {
  static const String none = 'none';
  static const String lookup = 'lookup';
  static const String save = 'save';
  static const String known = 'known';
  static const String undoKnown = 'undo_known';
  static const String relearn = 'relearn';
  static const String autoMaster = 'auto_master';
  static const String removeCard = 'remove_card';
}

/// Last first-attempt review outcome recorded on [VocabProfiles] (`L2`).
abstract final class VocabReviewOutcome {
  static const String none = 'none';
  static const String remembered = 'remembered';
  static const String forgot = 'forgot';
}

class VocabEntries extends Table {
  TextColumn get id => text()();
  TextColumn get lemma => text()();
  TextColumn get surface => text()();
  TextColumn get sentence => text()();
  TextColumn get bookId => text()();
  TextColumn get paragraphId => text()();
  TextColumn get dictSense => text()();
  TextColumn get contextSense => text()();
  TextColumn get senseSource =>
      text().withDefault(const Constant<String>(VocabSenseSource.none))();
  DateTimeColumn get createdAt => dateTime()();
  TextColumn get status =>
      text().withDefault(const Constant<String>(VocabStatus.learning))();
  DateTimeColumn get masteredAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

/// Example sentence & source association for a saved [VocabEntries] row (`L1.2`).
/// Allows one lemma card & one SM-2 schedule to retain multiple distinct usages
/// without overwriting earlier contexts or losing source book titles on delete.
class VocabContexts extends Table {
  TextColumn get id => text()();
  TextColumn get vocabId => text()();
  TextColumn get surface => text()();
  TextColumn get sentence => text()();
  TextColumn get bookId => text()();
  TextColumn get bookTitleSnapshot =>
      text().withDefault(const Constant<String>(''))();
  TextColumn get paragraphId => text()();
  TextColumn get contextSense => text()();
  TextColumn get senseSource =>
      text().withDefault(const Constant<String>(VocabSenseSource.none))();
  BoolColumn get isPrimary =>
      boolean().withDefault(const Constant<bool>(false))();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}

class ReviewStates extends Table {
  TextColumn get vocabId => text()();
  RealColumn get ease => real()();
  IntColumn get intervalDays => integer()();
  IntColumn get repetitions => integer()();
  DateTimeColumn get dueAt => dateTime()();
  DateTimeColumn get lastReviewedAt => dateTime().nullable()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{vocabId};
}

/// Explainable, reversible local per-word learning profile (`L2 · 建立能解释、能改回的档案`).
///
/// Tracks only minimal, privacy-respecting fields:
/// - Identity: `profileId` (`local`), `language` (`en`), `lemma`, latest `surface`,
///   optional `legacyVocabId` mapping, and optional last source book snapshot;
/// - Explicit actions & provenance (`manual` / `algorithm` / `unknown`);
/// - Bounded distinct active-lookup study days (`YYYY-MM-DD`, never full clickstreams,
///   excluding background prefetch, onboarding, and repeat renders);
/// - First-attempt review snapshot (`lastReviewOutcome`, `recentFirstAttemptLapses`);
/// - Explainability metadata (`ruleVersion`, monotonic `revision`).
class VocabProfiles extends Table {
  TextColumn get profileId =>
      text().withDefault(const Constant<String>('local'))();
  TextColumn get language => text().withDefault(const Constant<String>('en'))();
  TextColumn get lemma => text()();
  TextColumn get surface => text().withDefault(const Constant<String>(''))();
  TextColumn get legacyVocabId => text().nullable()();
  TextColumn get lastBookId => text().withDefault(const Constant<String>(''))();
  TextColumn get lastBookTitle =>
      text().withDefault(const Constant<String>(''))();
  TextColumn get userState =>
      text().withDefault(const Constant<String>(VocabProfileUserState.none))();
  TextColumn get lastAction =>
      text().withDefault(const Constant<String>(VocabProfileAction.none))();
  TextColumn get stateSource =>
      text().withDefault(const Constant<String>(VocabStateSource.unknown))();
  DateTimeColumn get stateUpdatedAt => dateTime().nullable()();
  TextColumn get recentLookupDays =>
      text().withDefault(const Constant<String>(''))();
  TextColumn get lastLookupDay =>
      text().withDefault(const Constant<String>(''))();
  TextColumn get lastReviewOutcome =>
      text().withDefault(const Constant<String>(VocabReviewOutcome.none))();
  DateTimeColumn get lastReviewedAt => dateTime().nullable()();
  IntColumn get recentFirstAttemptLapses =>
      integer().withDefault(const Constant<int>(0))();
  IntColumn get ruleVersion => integer().withDefault(const Constant<int>(1))();
  IntColumn get revision => integer().withDefault(const Constant<int>(1))();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{
    profileId,
    language,
    lemma,
  };
}

class AiCache extends Table {
  TextColumn get key => text()();
  TextColumn get value => text()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{key};
}

class Highlights extends Table {
  TextColumn get id => text()();
  TextColumn get bookId => text()();
  TextColumn get paragraphId => text()();
  DateTimeColumn get createdAt => dateTime()();

  @override
  Set<Column<Object>> get primaryKey => <Column<Object>>{id};
}
