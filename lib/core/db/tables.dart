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
