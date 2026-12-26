// GENERATED CODE - DO NOT MODIFY BY HAND

part of 'app_database.dart';

// ignore_for_file: type=lint
class $BooksTable extends Books with TableInfo<$BooksTable, Book> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $BooksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _authorMeta = const VerificationMeta('author');
  @override
  late final GeneratedColumn<String> author = GeneratedColumn<String>(
    'author',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sourceTypeMeta = const VerificationMeta(
    'sourceType',
  );
  @override
  late final GeneratedColumn<String> sourceType = GeneratedColumn<String>(
    'source_type',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _filePathMeta = const VerificationMeta(
    'filePath',
  );
  @override
  late final GeneratedColumn<String> filePath = GeneratedColumn<String>(
    'file_path',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _coverPathMeta = const VerificationMeta(
    'coverPath',
  );
  @override
  late final GeneratedColumn<String> coverPath = GeneratedColumn<String>(
    'cover_path',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _addedAtMeta = const VerificationMeta(
    'addedAt',
  );
  @override
  late final GeneratedColumn<DateTime> addedAt = GeneratedColumn<DateTime>(
    'added_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lastOpenedAtMeta = const VerificationMeta(
    'lastOpenedAt',
  );
  @override
  late final GeneratedColumn<DateTime> lastOpenedAt = GeneratedColumn<DateTime>(
    'last_opened_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _progressParagraphIdMeta =
      const VerificationMeta('progressParagraphId');
  @override
  late final GeneratedColumn<String> progressParagraphId =
      GeneratedColumn<String>(
        'progress_paragraph_id',
        aliasedName,
        true,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _progressPercentMeta = const VerificationMeta(
    'progressPercent',
  );
  @override
  late final GeneratedColumn<double> progressPercent = GeneratedColumn<double>(
    'progress_percent',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
    defaultValue: const Constant<double>(0.0),
  );
  static const VerificationMeta _progressOffsetMeta = const VerificationMeta(
    'progressOffset',
  );
  @override
  late final GeneratedColumn<int> progressOffset = GeneratedColumn<int>(
    'progress_offset',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _progressPdfPageMeta = const VerificationMeta(
    'progressPdfPage',
  );
  @override
  late final GeneratedColumn<int> progressPdfPage = GeneratedColumn<int>(
    'progress_pdf_page',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _progressPdfFractionMeta =
      const VerificationMeta('progressPdfFraction');
  @override
  late final GeneratedColumn<double> progressPdfFraction =
      GeneratedColumn<double>(
        'progress_pdf_fraction',
        aliasedName,
        true,
        type: DriftSqlType.double,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _horizontalPagingMeta = const VerificationMeta(
    'horizontalPaging',
  );
  @override
  late final GeneratedColumn<bool> horizontalPaging = GeneratedColumn<bool>(
    'horizontal_paging',
    aliasedName,
    true,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("horizontal_paging" IN (0, 1))',
    ),
  );
  static const VerificationMeta _contentHashMeta = const VerificationMeta(
    'contentHash',
  );
  @override
  late final GeneratedColumn<String> contentHash = GeneratedColumn<String>(
    'content_hash',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _readingModeMeta = const VerificationMeta(
    'readingMode',
  );
  @override
  late final GeneratedColumn<String> readingMode = GeneratedColumn<String>(
    'reading_mode',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _showInlineZhMeta = const VerificationMeta(
    'showInlineZh',
  );
  @override
  late final GeneratedColumn<bool> showInlineZh = GeneratedColumn<bool>(
    'show_inline_zh',
    aliasedName,
    true,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("show_inline_zh" IN (0, 1))',
    ),
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    title,
    author,
    sourceType,
    filePath,
    coverPath,
    addedAt,
    lastOpenedAt,
    progressParagraphId,
    progressPercent,
    progressOffset,
    progressPdfPage,
    progressPdfFraction,
    horizontalPaging,
    contentHash,
    readingMode,
    showInlineZh,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'books';
  @override
  VerificationContext validateIntegrity(
    Insertable<Book> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    if (data.containsKey('author')) {
      context.handle(
        _authorMeta,
        author.isAcceptableOrUnknown(data['author']!, _authorMeta),
      );
    } else if (isInserting) {
      context.missing(_authorMeta);
    }
    if (data.containsKey('source_type')) {
      context.handle(
        _sourceTypeMeta,
        sourceType.isAcceptableOrUnknown(data['source_type']!, _sourceTypeMeta),
      );
    } else if (isInserting) {
      context.missing(_sourceTypeMeta);
    }
    if (data.containsKey('file_path')) {
      context.handle(
        _filePathMeta,
        filePath.isAcceptableOrUnknown(data['file_path']!, _filePathMeta),
      );
    } else if (isInserting) {
      context.missing(_filePathMeta);
    }
    if (data.containsKey('cover_path')) {
      context.handle(
        _coverPathMeta,
        coverPath.isAcceptableOrUnknown(data['cover_path']!, _coverPathMeta),
      );
    }
    if (data.containsKey('added_at')) {
      context.handle(
        _addedAtMeta,
        addedAt.isAcceptableOrUnknown(data['added_at']!, _addedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_addedAtMeta);
    }
    if (data.containsKey('last_opened_at')) {
      context.handle(
        _lastOpenedAtMeta,
        lastOpenedAt.isAcceptableOrUnknown(
          data['last_opened_at']!,
          _lastOpenedAtMeta,
        ),
      );
    }
    if (data.containsKey('progress_paragraph_id')) {
      context.handle(
        _progressParagraphIdMeta,
        progressParagraphId.isAcceptableOrUnknown(
          data['progress_paragraph_id']!,
          _progressParagraphIdMeta,
        ),
      );
    }
    if (data.containsKey('progress_percent')) {
      context.handle(
        _progressPercentMeta,
        progressPercent.isAcceptableOrUnknown(
          data['progress_percent']!,
          _progressPercentMeta,
        ),
      );
    }
    if (data.containsKey('progress_offset')) {
      context.handle(
        _progressOffsetMeta,
        progressOffset.isAcceptableOrUnknown(
          data['progress_offset']!,
          _progressOffsetMeta,
        ),
      );
    }
    if (data.containsKey('progress_pdf_page')) {
      context.handle(
        _progressPdfPageMeta,
        progressPdfPage.isAcceptableOrUnknown(
          data['progress_pdf_page']!,
          _progressPdfPageMeta,
        ),
      );
    }
    if (data.containsKey('progress_pdf_fraction')) {
      context.handle(
        _progressPdfFractionMeta,
        progressPdfFraction.isAcceptableOrUnknown(
          data['progress_pdf_fraction']!,
          _progressPdfFractionMeta,
        ),
      );
    }
    if (data.containsKey('horizontal_paging')) {
      context.handle(
        _horizontalPagingMeta,
        horizontalPaging.isAcceptableOrUnknown(
          data['horizontal_paging']!,
          _horizontalPagingMeta,
        ),
      );
    }
    if (data.containsKey('content_hash')) {
      context.handle(
        _contentHashMeta,
        contentHash.isAcceptableOrUnknown(
          data['content_hash']!,
          _contentHashMeta,
        ),
      );
    }
    if (data.containsKey('reading_mode')) {
      context.handle(
        _readingModeMeta,
        readingMode.isAcceptableOrUnknown(
          data['reading_mode']!,
          _readingModeMeta,
        ),
      );
    }
    if (data.containsKey('show_inline_zh')) {
      context.handle(
        _showInlineZhMeta,
        showInlineZh.isAcceptableOrUnknown(
          data['show_inline_zh']!,
          _showInlineZhMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Book map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Book(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
      author: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}author'],
      )!,
      sourceType: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}source_type'],
      )!,
      filePath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}file_path'],
      )!,
      coverPath: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}cover_path'],
      ),
      addedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}added_at'],
      )!,
      lastOpenedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}last_opened_at'],
      ),
      progressParagraphId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}progress_paragraph_id'],
      ),
      progressPercent: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}progress_percent'],
      )!,
      progressOffset: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}progress_offset'],
      ),
      progressPdfPage: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}progress_pdf_page'],
      ),
      progressPdfFraction: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}progress_pdf_fraction'],
      ),
      horizontalPaging: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}horizontal_paging'],
      ),
      contentHash: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}content_hash'],
      ),
      readingMode: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}reading_mode'],
      ),
      showInlineZh: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}show_inline_zh'],
      ),
    );
  }

  @override
  $BooksTable createAlias(String alias) {
    return $BooksTable(attachedDatabase, alias);
  }
}

class Book extends DataClass implements Insertable<Book> {
  final String id;
  final String title;
  final String author;
  final String sourceType;
  final String filePath;
  final String? coverPath;
  final DateTime addedAt;
  final DateTime? lastOpenedAt;
  final String? progressParagraphId;
  final double progressPercent;
  final int? progressOffset;
  final int? progressPdfPage;
  final double? progressPdfFraction;
  final bool? horizontalPaging;
  final String? contentHash;
  final String? readingMode;
  final bool? showInlineZh;
  const Book({
    required this.id,
    required this.title,
    required this.author,
    required this.sourceType,
    required this.filePath,
    this.coverPath,
    required this.addedAt,
    this.lastOpenedAt,
    this.progressParagraphId,
    required this.progressPercent,
    this.progressOffset,
    this.progressPdfPage,
    this.progressPdfFraction,
    this.horizontalPaging,
    this.contentHash,
    this.readingMode,
    this.showInlineZh,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['title'] = Variable<String>(title);
    map['author'] = Variable<String>(author);
    map['source_type'] = Variable<String>(sourceType);
    map['file_path'] = Variable<String>(filePath);
    if (!nullToAbsent || coverPath != null) {
      map['cover_path'] = Variable<String>(coverPath);
    }
    map['added_at'] = Variable<DateTime>(addedAt);
    if (!nullToAbsent || lastOpenedAt != null) {
      map['last_opened_at'] = Variable<DateTime>(lastOpenedAt);
    }
    if (!nullToAbsent || progressParagraphId != null) {
      map['progress_paragraph_id'] = Variable<String>(progressParagraphId);
    }
    map['progress_percent'] = Variable<double>(progressPercent);
    if (!nullToAbsent || progressOffset != null) {
      map['progress_offset'] = Variable<int>(progressOffset);
    }
    if (!nullToAbsent || progressPdfPage != null) {
      map['progress_pdf_page'] = Variable<int>(progressPdfPage);
    }
    if (!nullToAbsent || progressPdfFraction != null) {
      map['progress_pdf_fraction'] = Variable<double>(progressPdfFraction);
    }
    if (!nullToAbsent || horizontalPaging != null) {
      map['horizontal_paging'] = Variable<bool>(horizontalPaging);
    }
    if (!nullToAbsent || contentHash != null) {
      map['content_hash'] = Variable<String>(contentHash);
    }
    if (!nullToAbsent || readingMode != null) {
      map['reading_mode'] = Variable<String>(readingMode);
    }
    if (!nullToAbsent || showInlineZh != null) {
      map['show_inline_zh'] = Variable<bool>(showInlineZh);
    }
    return map;
  }

  BooksCompanion toCompanion(bool nullToAbsent) {
    return BooksCompanion(
      id: Value(id),
      title: Value(title),
      author: Value(author),
      sourceType: Value(sourceType),
      filePath: Value(filePath),
      coverPath: coverPath == null && nullToAbsent
          ? const Value.absent()
          : Value(coverPath),
      addedAt: Value(addedAt),
      lastOpenedAt: lastOpenedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastOpenedAt),
      progressParagraphId: progressParagraphId == null && nullToAbsent
          ? const Value.absent()
          : Value(progressParagraphId),
      progressPercent: Value(progressPercent),
      progressOffset: progressOffset == null && nullToAbsent
          ? const Value.absent()
          : Value(progressOffset),
      progressPdfPage: progressPdfPage == null && nullToAbsent
          ? const Value.absent()
          : Value(progressPdfPage),
      progressPdfFraction: progressPdfFraction == null && nullToAbsent
          ? const Value.absent()
          : Value(progressPdfFraction),
      horizontalPaging: horizontalPaging == null && nullToAbsent
          ? const Value.absent()
          : Value(horizontalPaging),
      contentHash: contentHash == null && nullToAbsent
          ? const Value.absent()
          : Value(contentHash),
      readingMode: readingMode == null && nullToAbsent
          ? const Value.absent()
          : Value(readingMode),
      showInlineZh: showInlineZh == null && nullToAbsent
          ? const Value.absent()
          : Value(showInlineZh),
    );
  }

  factory Book.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Book(
      id: serializer.fromJson<String>(json['id']),
      title: serializer.fromJson<String>(json['title']),
      author: serializer.fromJson<String>(json['author']),
      sourceType: serializer.fromJson<String>(json['sourceType']),
      filePath: serializer.fromJson<String>(json['filePath']),
      coverPath: serializer.fromJson<String?>(json['coverPath']),
      addedAt: serializer.fromJson<DateTime>(json['addedAt']),
      lastOpenedAt: serializer.fromJson<DateTime?>(json['lastOpenedAt']),
      progressParagraphId: serializer.fromJson<String?>(
        json['progressParagraphId'],
      ),
      progressPercent: serializer.fromJson<double>(json['progressPercent']),
      progressOffset: serializer.fromJson<int?>(json['progressOffset']),
      progressPdfPage: serializer.fromJson<int?>(json['progressPdfPage']),
      progressPdfFraction: serializer.fromJson<double?>(
        json['progressPdfFraction'],
      ),
      horizontalPaging: serializer.fromJson<bool?>(json['horizontalPaging']),
      contentHash: serializer.fromJson<String?>(json['contentHash']),
      readingMode: serializer.fromJson<String?>(json['readingMode']),
      showInlineZh: serializer.fromJson<bool?>(json['showInlineZh']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'title': serializer.toJson<String>(title),
      'author': serializer.toJson<String>(author),
      'sourceType': serializer.toJson<String>(sourceType),
      'filePath': serializer.toJson<String>(filePath),
      'coverPath': serializer.toJson<String?>(coverPath),
      'addedAt': serializer.toJson<DateTime>(addedAt),
      'lastOpenedAt': serializer.toJson<DateTime?>(lastOpenedAt),
      'progressParagraphId': serializer.toJson<String?>(progressParagraphId),
      'progressPercent': serializer.toJson<double>(progressPercent),
      'progressOffset': serializer.toJson<int?>(progressOffset),
      'progressPdfPage': serializer.toJson<int?>(progressPdfPage),
      'progressPdfFraction': serializer.toJson<double?>(progressPdfFraction),
      'horizontalPaging': serializer.toJson<bool?>(horizontalPaging),
      'contentHash': serializer.toJson<String?>(contentHash),
      'readingMode': serializer.toJson<String?>(readingMode),
      'showInlineZh': serializer.toJson<bool?>(showInlineZh),
    };
  }

  Book copyWith({
    String? id,
    String? title,
    String? author,
    String? sourceType,
    String? filePath,
    Value<String?> coverPath = const Value.absent(),
    DateTime? addedAt,
    Value<DateTime?> lastOpenedAt = const Value.absent(),
    Value<String?> progressParagraphId = const Value.absent(),
    double? progressPercent,
    Value<int?> progressOffset = const Value.absent(),
    Value<int?> progressPdfPage = const Value.absent(),
    Value<double?> progressPdfFraction = const Value.absent(),
    Value<bool?> horizontalPaging = const Value.absent(),
    Value<String?> contentHash = const Value.absent(),
    Value<String?> readingMode = const Value.absent(),
    Value<bool?> showInlineZh = const Value.absent(),
  }) => Book(
    id: id ?? this.id,
    title: title ?? this.title,
    author: author ?? this.author,
    sourceType: sourceType ?? this.sourceType,
    filePath: filePath ?? this.filePath,
    coverPath: coverPath.present ? coverPath.value : this.coverPath,
    addedAt: addedAt ?? this.addedAt,
    lastOpenedAt: lastOpenedAt.present ? lastOpenedAt.value : this.lastOpenedAt,
    progressParagraphId: progressParagraphId.present
        ? progressParagraphId.value
        : this.progressParagraphId,
    progressPercent: progressPercent ?? this.progressPercent,
    progressOffset: progressOffset.present
        ? progressOffset.value
        : this.progressOffset,
    progressPdfPage: progressPdfPage.present
        ? progressPdfPage.value
        : this.progressPdfPage,
    progressPdfFraction: progressPdfFraction.present
        ? progressPdfFraction.value
        : this.progressPdfFraction,
    horizontalPaging: horizontalPaging.present
        ? horizontalPaging.value
        : this.horizontalPaging,
    contentHash: contentHash.present ? contentHash.value : this.contentHash,
    readingMode: readingMode.present ? readingMode.value : this.readingMode,
    showInlineZh: showInlineZh.present ? showInlineZh.value : this.showInlineZh,
  );
  Book copyWithCompanion(BooksCompanion data) {
    return Book(
      id: data.id.present ? data.id.value : this.id,
      title: data.title.present ? data.title.value : this.title,
      author: data.author.present ? data.author.value : this.author,
      sourceType: data.sourceType.present
          ? data.sourceType.value
          : this.sourceType,
      filePath: data.filePath.present ? data.filePath.value : this.filePath,
      coverPath: data.coverPath.present ? data.coverPath.value : this.coverPath,
      addedAt: data.addedAt.present ? data.addedAt.value : this.addedAt,
      lastOpenedAt: data.lastOpenedAt.present
          ? data.lastOpenedAt.value
          : this.lastOpenedAt,
      progressParagraphId: data.progressParagraphId.present
          ? data.progressParagraphId.value
          : this.progressParagraphId,
      progressPercent: data.progressPercent.present
          ? data.progressPercent.value
          : this.progressPercent,
      progressOffset: data.progressOffset.present
          ? data.progressOffset.value
          : this.progressOffset,
      progressPdfPage: data.progressPdfPage.present
          ? data.progressPdfPage.value
          : this.progressPdfPage,
      progressPdfFraction: data.progressPdfFraction.present
          ? data.progressPdfFraction.value
          : this.progressPdfFraction,
      horizontalPaging: data.horizontalPaging.present
          ? data.horizontalPaging.value
          : this.horizontalPaging,
      contentHash: data.contentHash.present
          ? data.contentHash.value
          : this.contentHash,
      readingMode: data.readingMode.present
          ? data.readingMode.value
          : this.readingMode,
      showInlineZh: data.showInlineZh.present
          ? data.showInlineZh.value
          : this.showInlineZh,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Book(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('author: $author, ')
          ..write('sourceType: $sourceType, ')
          ..write('filePath: $filePath, ')
          ..write('coverPath: $coverPath, ')
          ..write('addedAt: $addedAt, ')
          ..write('lastOpenedAt: $lastOpenedAt, ')
          ..write('progressParagraphId: $progressParagraphId, ')
          ..write('progressPercent: $progressPercent, ')
          ..write('progressOffset: $progressOffset, ')
          ..write('progressPdfPage: $progressPdfPage, ')
          ..write('progressPdfFraction: $progressPdfFraction, ')
          ..write('horizontalPaging: $horizontalPaging, ')
          ..write('contentHash: $contentHash, ')
          ..write('readingMode: $readingMode, ')
          ..write('showInlineZh: $showInlineZh')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    title,
    author,
    sourceType,
    filePath,
    coverPath,
    addedAt,
    lastOpenedAt,
    progressParagraphId,
    progressPercent,
    progressOffset,
    progressPdfPage,
    progressPdfFraction,
    horizontalPaging,
    contentHash,
    readingMode,
    showInlineZh,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Book &&
          other.id == this.id &&
          other.title == this.title &&
          other.author == this.author &&
          other.sourceType == this.sourceType &&
          other.filePath == this.filePath &&
          other.coverPath == this.coverPath &&
          other.addedAt == this.addedAt &&
          other.lastOpenedAt == this.lastOpenedAt &&
          other.progressParagraphId == this.progressParagraphId &&
          other.progressPercent == this.progressPercent &&
          other.progressOffset == this.progressOffset &&
          other.progressPdfPage == this.progressPdfPage &&
          other.progressPdfFraction == this.progressPdfFraction &&
          other.horizontalPaging == this.horizontalPaging &&
          other.contentHash == this.contentHash &&
          other.readingMode == this.readingMode &&
          other.showInlineZh == this.showInlineZh);
}

class BooksCompanion extends UpdateCompanion<Book> {
  final Value<String> id;
  final Value<String> title;
  final Value<String> author;
  final Value<String> sourceType;
  final Value<String> filePath;
  final Value<String?> coverPath;
  final Value<DateTime> addedAt;
  final Value<DateTime?> lastOpenedAt;
  final Value<String?> progressParagraphId;
  final Value<double> progressPercent;
  final Value<int?> progressOffset;
  final Value<int?> progressPdfPage;
  final Value<double?> progressPdfFraction;
  final Value<bool?> horizontalPaging;
  final Value<String?> contentHash;
  final Value<String?> readingMode;
  final Value<bool?> showInlineZh;
  final Value<int> rowid;
  const BooksCompanion({
    this.id = const Value.absent(),
    this.title = const Value.absent(),
    this.author = const Value.absent(),
    this.sourceType = const Value.absent(),
    this.filePath = const Value.absent(),
    this.coverPath = const Value.absent(),
    this.addedAt = const Value.absent(),
    this.lastOpenedAt = const Value.absent(),
    this.progressParagraphId = const Value.absent(),
    this.progressPercent = const Value.absent(),
    this.progressOffset = const Value.absent(),
    this.progressPdfPage = const Value.absent(),
    this.progressPdfFraction = const Value.absent(),
    this.horizontalPaging = const Value.absent(),
    this.contentHash = const Value.absent(),
    this.readingMode = const Value.absent(),
    this.showInlineZh = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  BooksCompanion.insert({
    required String id,
    required String title,
    required String author,
    required String sourceType,
    required String filePath,
    this.coverPath = const Value.absent(),
    required DateTime addedAt,
    this.lastOpenedAt = const Value.absent(),
    this.progressParagraphId = const Value.absent(),
    this.progressPercent = const Value.absent(),
    this.progressOffset = const Value.absent(),
    this.progressPdfPage = const Value.absent(),
    this.progressPdfFraction = const Value.absent(),
    this.horizontalPaging = const Value.absent(),
    this.contentHash = const Value.absent(),
    this.readingMode = const Value.absent(),
    this.showInlineZh = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       title = Value(title),
       author = Value(author),
       sourceType = Value(sourceType),
       filePath = Value(filePath),
       addedAt = Value(addedAt);
  static Insertable<Book> custom({
    Expression<String>? id,
    Expression<String>? title,
    Expression<String>? author,
    Expression<String>? sourceType,
    Expression<String>? filePath,
    Expression<String>? coverPath,
    Expression<DateTime>? addedAt,
    Expression<DateTime>? lastOpenedAt,
    Expression<String>? progressParagraphId,
    Expression<double>? progressPercent,
    Expression<int>? progressOffset,
    Expression<int>? progressPdfPage,
    Expression<double>? progressPdfFraction,
    Expression<bool>? horizontalPaging,
    Expression<String>? contentHash,
    Expression<String>? readingMode,
    Expression<bool>? showInlineZh,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (title != null) 'title': title,
      if (author != null) 'author': author,
      if (sourceType != null) 'source_type': sourceType,
      if (filePath != null) 'file_path': filePath,
      if (coverPath != null) 'cover_path': coverPath,
      if (addedAt != null) 'added_at': addedAt,
      if (lastOpenedAt != null) 'last_opened_at': lastOpenedAt,
      if (progressParagraphId != null)
        'progress_paragraph_id': progressParagraphId,
      if (progressPercent != null) 'progress_percent': progressPercent,
      if (progressOffset != null) 'progress_offset': progressOffset,
      if (progressPdfPage != null) 'progress_pdf_page': progressPdfPage,
      if (progressPdfFraction != null)
        'progress_pdf_fraction': progressPdfFraction,
      if (horizontalPaging != null) 'horizontal_paging': horizontalPaging,
      if (contentHash != null) 'content_hash': contentHash,
      if (readingMode != null) 'reading_mode': readingMode,
      if (showInlineZh != null) 'show_inline_zh': showInlineZh,
      if (rowid != null) 'rowid': rowid,
    });
  }

  BooksCompanion copyWith({
    Value<String>? id,
    Value<String>? title,
    Value<String>? author,
    Value<String>? sourceType,
    Value<String>? filePath,
    Value<String?>? coverPath,
    Value<DateTime>? addedAt,
    Value<DateTime?>? lastOpenedAt,
    Value<String?>? progressParagraphId,
    Value<double>? progressPercent,
    Value<int?>? progressOffset,
    Value<int?>? progressPdfPage,
    Value<double?>? progressPdfFraction,
    Value<bool?>? horizontalPaging,
    Value<String?>? contentHash,
    Value<String?>? readingMode,
    Value<bool?>? showInlineZh,
    Value<int>? rowid,
  }) {
    return BooksCompanion(
      id: id ?? this.id,
      title: title ?? this.title,
      author: author ?? this.author,
      sourceType: sourceType ?? this.sourceType,
      filePath: filePath ?? this.filePath,
      coverPath: coverPath ?? this.coverPath,
      addedAt: addedAt ?? this.addedAt,
      lastOpenedAt: lastOpenedAt ?? this.lastOpenedAt,
      progressParagraphId: progressParagraphId ?? this.progressParagraphId,
      progressPercent: progressPercent ?? this.progressPercent,
      progressOffset: progressOffset ?? this.progressOffset,
      progressPdfPage: progressPdfPage ?? this.progressPdfPage,
      progressPdfFraction: progressPdfFraction ?? this.progressPdfFraction,
      horizontalPaging: horizontalPaging ?? this.horizontalPaging,
      contentHash: contentHash ?? this.contentHash,
      readingMode: readingMode ?? this.readingMode,
      showInlineZh: showInlineZh ?? this.showInlineZh,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (author.present) {
      map['author'] = Variable<String>(author.value);
    }
    if (sourceType.present) {
      map['source_type'] = Variable<String>(sourceType.value);
    }
    if (filePath.present) {
      map['file_path'] = Variable<String>(filePath.value);
    }
    if (coverPath.present) {
      map['cover_path'] = Variable<String>(coverPath.value);
    }
    if (addedAt.present) {
      map['added_at'] = Variable<DateTime>(addedAt.value);
    }
    if (lastOpenedAt.present) {
      map['last_opened_at'] = Variable<DateTime>(lastOpenedAt.value);
    }
    if (progressParagraphId.present) {
      map['progress_paragraph_id'] = Variable<String>(
        progressParagraphId.value,
      );
    }
    if (progressPercent.present) {
      map['progress_percent'] = Variable<double>(progressPercent.value);
    }
    if (progressOffset.present) {
      map['progress_offset'] = Variable<int>(progressOffset.value);
    }
    if (progressPdfPage.present) {
      map['progress_pdf_page'] = Variable<int>(progressPdfPage.value);
    }
    if (progressPdfFraction.present) {
      map['progress_pdf_fraction'] = Variable<double>(
        progressPdfFraction.value,
      );
    }
    if (horizontalPaging.present) {
      map['horizontal_paging'] = Variable<bool>(horizontalPaging.value);
    }
    if (contentHash.present) {
      map['content_hash'] = Variable<String>(contentHash.value);
    }
    if (readingMode.present) {
      map['reading_mode'] = Variable<String>(readingMode.value);
    }
    if (showInlineZh.present) {
      map['show_inline_zh'] = Variable<bool>(showInlineZh.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('BooksCompanion(')
          ..write('id: $id, ')
          ..write('title: $title, ')
          ..write('author: $author, ')
          ..write('sourceType: $sourceType, ')
          ..write('filePath: $filePath, ')
          ..write('coverPath: $coverPath, ')
          ..write('addedAt: $addedAt, ')
          ..write('lastOpenedAt: $lastOpenedAt, ')
          ..write('progressParagraphId: $progressParagraphId, ')
          ..write('progressPercent: $progressPercent, ')
          ..write('progressOffset: $progressOffset, ')
          ..write('progressPdfPage: $progressPdfPage, ')
          ..write('progressPdfFraction: $progressPdfFraction, ')
          ..write('horizontalPaging: $horizontalPaging, ')
          ..write('contentHash: $contentHash, ')
          ..write('readingMode: $readingMode, ')
          ..write('showInlineZh: $showInlineZh, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ChaptersTable extends Chapters with TableInfo<$ChaptersTable, Chapter> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ChaptersTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bookIdMeta = const VerificationMeta('bookId');
  @override
  late final GeneratedColumn<String> bookId = GeneratedColumn<String>(
    'book_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _indexMeta = const VerificationMeta('index');
  @override
  late final GeneratedColumn<int> index = GeneratedColumn<int>(
    'index',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _titleMeta = const VerificationMeta('title');
  @override
  late final GeneratedColumn<String> title = GeneratedColumn<String>(
    'title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, bookId, index, title];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'chapters';
  @override
  VerificationContext validateIntegrity(
    Insertable<Chapter> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('book_id')) {
      context.handle(
        _bookIdMeta,
        bookId.isAcceptableOrUnknown(data['book_id']!, _bookIdMeta),
      );
    } else if (isInserting) {
      context.missing(_bookIdMeta);
    }
    if (data.containsKey('index')) {
      context.handle(
        _indexMeta,
        index.isAcceptableOrUnknown(data['index']!, _indexMeta),
      );
    } else if (isInserting) {
      context.missing(_indexMeta);
    }
    if (data.containsKey('title')) {
      context.handle(
        _titleMeta,
        title.isAcceptableOrUnknown(data['title']!, _titleMeta),
      );
    } else if (isInserting) {
      context.missing(_titleMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Chapter map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Chapter(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      bookId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}book_id'],
      )!,
      index: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}index'],
      )!,
      title: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}title'],
      )!,
    );
  }

  @override
  $ChaptersTable createAlias(String alias) {
    return $ChaptersTable(attachedDatabase, alias);
  }
}

class Chapter extends DataClass implements Insertable<Chapter> {
  final String id;
  final String bookId;
  final int index;
  final String title;
  const Chapter({
    required this.id,
    required this.bookId,
    required this.index,
    required this.title,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['book_id'] = Variable<String>(bookId);
    map['index'] = Variable<int>(index);
    map['title'] = Variable<String>(title);
    return map;
  }

  ChaptersCompanion toCompanion(bool nullToAbsent) {
    return ChaptersCompanion(
      id: Value(id),
      bookId: Value(bookId),
      index: Value(index),
      title: Value(title),
    );
  }

  factory Chapter.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Chapter(
      id: serializer.fromJson<String>(json['id']),
      bookId: serializer.fromJson<String>(json['bookId']),
      index: serializer.fromJson<int>(json['index']),
      title: serializer.fromJson<String>(json['title']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'bookId': serializer.toJson<String>(bookId),
      'index': serializer.toJson<int>(index),
      'title': serializer.toJson<String>(title),
    };
  }

  Chapter copyWith({String? id, String? bookId, int? index, String? title}) =>
      Chapter(
        id: id ?? this.id,
        bookId: bookId ?? this.bookId,
        index: index ?? this.index,
        title: title ?? this.title,
      );
  Chapter copyWithCompanion(ChaptersCompanion data) {
    return Chapter(
      id: data.id.present ? data.id.value : this.id,
      bookId: data.bookId.present ? data.bookId.value : this.bookId,
      index: data.index.present ? data.index.value : this.index,
      title: data.title.present ? data.title.value : this.title,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Chapter(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('index: $index, ')
          ..write('title: $title')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, bookId, index, title);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Chapter &&
          other.id == this.id &&
          other.bookId == this.bookId &&
          other.index == this.index &&
          other.title == this.title);
}

class ChaptersCompanion extends UpdateCompanion<Chapter> {
  final Value<String> id;
  final Value<String> bookId;
  final Value<int> index;
  final Value<String> title;
  final Value<int> rowid;
  const ChaptersCompanion({
    this.id = const Value.absent(),
    this.bookId = const Value.absent(),
    this.index = const Value.absent(),
    this.title = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ChaptersCompanion.insert({
    required String id,
    required String bookId,
    required int index,
    required String title,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       bookId = Value(bookId),
       index = Value(index),
       title = Value(title);
  static Insertable<Chapter> custom({
    Expression<String>? id,
    Expression<String>? bookId,
    Expression<int>? index,
    Expression<String>? title,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (bookId != null) 'book_id': bookId,
      if (index != null) 'index': index,
      if (title != null) 'title': title,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ChaptersCompanion copyWith({
    Value<String>? id,
    Value<String>? bookId,
    Value<int>? index,
    Value<String>? title,
    Value<int>? rowid,
  }) {
    return ChaptersCompanion(
      id: id ?? this.id,
      bookId: bookId ?? this.bookId,
      index: index ?? this.index,
      title: title ?? this.title,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (bookId.present) {
      map['book_id'] = Variable<String>(bookId.value);
    }
    if (index.present) {
      map['index'] = Variable<int>(index.value);
    }
    if (title.present) {
      map['title'] = Variable<String>(title.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ChaptersCompanion(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('index: $index, ')
          ..write('title: $title, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ParagraphsTable extends Paragraphs
    with TableInfo<$ParagraphsTable, Paragraph> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ParagraphsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bookIdMeta = const VerificationMeta('bookId');
  @override
  late final GeneratedColumn<String> bookId = GeneratedColumn<String>(
    'book_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _chapterIdMeta = const VerificationMeta(
    'chapterId',
  );
  @override
  late final GeneratedColumn<String> chapterId = GeneratedColumn<String>(
    'chapter_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _indexMeta = const VerificationMeta('index');
  @override
  late final GeneratedColumn<int> index = GeneratedColumn<int>(
    'index',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _contentMeta = const VerificationMeta(
    'content',
  );
  @override
  late final GeneratedColumn<String> content = GeneratedColumn<String>(
    'text',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sourcePdfPageMeta = const VerificationMeta(
    'sourcePdfPage',
  );
  @override
  late final GeneratedColumn<int> sourcePdfPage = GeneratedColumn<int>(
    'source_pdf_page',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    bookId,
    chapterId,
    index,
    content,
    sourcePdfPage,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'paragraphs';
  @override
  VerificationContext validateIntegrity(
    Insertable<Paragraph> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('book_id')) {
      context.handle(
        _bookIdMeta,
        bookId.isAcceptableOrUnknown(data['book_id']!, _bookIdMeta),
      );
    } else if (isInserting) {
      context.missing(_bookIdMeta);
    }
    if (data.containsKey('chapter_id')) {
      context.handle(
        _chapterIdMeta,
        chapterId.isAcceptableOrUnknown(data['chapter_id']!, _chapterIdMeta),
      );
    } else if (isInserting) {
      context.missing(_chapterIdMeta);
    }
    if (data.containsKey('index')) {
      context.handle(
        _indexMeta,
        index.isAcceptableOrUnknown(data['index']!, _indexMeta),
      );
    } else if (isInserting) {
      context.missing(_indexMeta);
    }
    if (data.containsKey('text')) {
      context.handle(
        _contentMeta,
        content.isAcceptableOrUnknown(data['text']!, _contentMeta),
      );
    } else if (isInserting) {
      context.missing(_contentMeta);
    }
    if (data.containsKey('source_pdf_page')) {
      context.handle(
        _sourcePdfPageMeta,
        sourcePdfPage.isAcceptableOrUnknown(
          data['source_pdf_page']!,
          _sourcePdfPageMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Paragraph map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Paragraph(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      bookId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}book_id'],
      )!,
      chapterId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}chapter_id'],
      )!,
      index: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}index'],
      )!,
      content: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}text'],
      )!,
      sourcePdfPage: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}source_pdf_page'],
      ),
    );
  }

  @override
  $ParagraphsTable createAlias(String alias) {
    return $ParagraphsTable(attachedDatabase, alias);
  }
}

class Paragraph extends DataClass implements Insertable<Paragraph> {
  final String id;
  final String bookId;
  final String chapterId;
  final int index;
  final String content;
  final int? sourcePdfPage;
  const Paragraph({
    required this.id,
    required this.bookId,
    required this.chapterId,
    required this.index,
    required this.content,
    this.sourcePdfPage,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['book_id'] = Variable<String>(bookId);
    map['chapter_id'] = Variable<String>(chapterId);
    map['index'] = Variable<int>(index);
    map['text'] = Variable<String>(content);
    if (!nullToAbsent || sourcePdfPage != null) {
      map['source_pdf_page'] = Variable<int>(sourcePdfPage);
    }
    return map;
  }

  ParagraphsCompanion toCompanion(bool nullToAbsent) {
    return ParagraphsCompanion(
      id: Value(id),
      bookId: Value(bookId),
      chapterId: Value(chapterId),
      index: Value(index),
      content: Value(content),
      sourcePdfPage: sourcePdfPage == null && nullToAbsent
          ? const Value.absent()
          : Value(sourcePdfPage),
    );
  }

  factory Paragraph.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Paragraph(
      id: serializer.fromJson<String>(json['id']),
      bookId: serializer.fromJson<String>(json['bookId']),
      chapterId: serializer.fromJson<String>(json['chapterId']),
      index: serializer.fromJson<int>(json['index']),
      content: serializer.fromJson<String>(json['content']),
      sourcePdfPage: serializer.fromJson<int?>(json['sourcePdfPage']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'bookId': serializer.toJson<String>(bookId),
      'chapterId': serializer.toJson<String>(chapterId),
      'index': serializer.toJson<int>(index),
      'content': serializer.toJson<String>(content),
      'sourcePdfPage': serializer.toJson<int?>(sourcePdfPage),
    };
  }

  Paragraph copyWith({
    String? id,
    String? bookId,
    String? chapterId,
    int? index,
    String? content,
    Value<int?> sourcePdfPage = const Value.absent(),
  }) => Paragraph(
    id: id ?? this.id,
    bookId: bookId ?? this.bookId,
    chapterId: chapterId ?? this.chapterId,
    index: index ?? this.index,
    content: content ?? this.content,
    sourcePdfPage: sourcePdfPage.present
        ? sourcePdfPage.value
        : this.sourcePdfPage,
  );
  Paragraph copyWithCompanion(ParagraphsCompanion data) {
    return Paragraph(
      id: data.id.present ? data.id.value : this.id,
      bookId: data.bookId.present ? data.bookId.value : this.bookId,
      chapterId: data.chapterId.present ? data.chapterId.value : this.chapterId,
      index: data.index.present ? data.index.value : this.index,
      content: data.content.present ? data.content.value : this.content,
      sourcePdfPage: data.sourcePdfPage.present
          ? data.sourcePdfPage.value
          : this.sourcePdfPage,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Paragraph(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('chapterId: $chapterId, ')
          ..write('index: $index, ')
          ..write('content: $content, ')
          ..write('sourcePdfPage: $sourcePdfPage')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode =>
      Object.hash(id, bookId, chapterId, index, content, sourcePdfPage);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Paragraph &&
          other.id == this.id &&
          other.bookId == this.bookId &&
          other.chapterId == this.chapterId &&
          other.index == this.index &&
          other.content == this.content &&
          other.sourcePdfPage == this.sourcePdfPage);
}

class ParagraphsCompanion extends UpdateCompanion<Paragraph> {
  final Value<String> id;
  final Value<String> bookId;
  final Value<String> chapterId;
  final Value<int> index;
  final Value<String> content;
  final Value<int?> sourcePdfPage;
  final Value<int> rowid;
  const ParagraphsCompanion({
    this.id = const Value.absent(),
    this.bookId = const Value.absent(),
    this.chapterId = const Value.absent(),
    this.index = const Value.absent(),
    this.content = const Value.absent(),
    this.sourcePdfPage = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ParagraphsCompanion.insert({
    required String id,
    required String bookId,
    required String chapterId,
    required int index,
    required String content,
    this.sourcePdfPage = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       bookId = Value(bookId),
       chapterId = Value(chapterId),
       index = Value(index),
       content = Value(content);
  static Insertable<Paragraph> custom({
    Expression<String>? id,
    Expression<String>? bookId,
    Expression<String>? chapterId,
    Expression<int>? index,
    Expression<String>? content,
    Expression<int>? sourcePdfPage,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (bookId != null) 'book_id': bookId,
      if (chapterId != null) 'chapter_id': chapterId,
      if (index != null) 'index': index,
      if (content != null) 'text': content,
      if (sourcePdfPage != null) 'source_pdf_page': sourcePdfPage,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ParagraphsCompanion copyWith({
    Value<String>? id,
    Value<String>? bookId,
    Value<String>? chapterId,
    Value<int>? index,
    Value<String>? content,
    Value<int?>? sourcePdfPage,
    Value<int>? rowid,
  }) {
    return ParagraphsCompanion(
      id: id ?? this.id,
      bookId: bookId ?? this.bookId,
      chapterId: chapterId ?? this.chapterId,
      index: index ?? this.index,
      content: content ?? this.content,
      sourcePdfPage: sourcePdfPage ?? this.sourcePdfPage,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (bookId.present) {
      map['book_id'] = Variable<String>(bookId.value);
    }
    if (chapterId.present) {
      map['chapter_id'] = Variable<String>(chapterId.value);
    }
    if (index.present) {
      map['index'] = Variable<int>(index.value);
    }
    if (content.present) {
      map['text'] = Variable<String>(content.value);
    }
    if (sourcePdfPage.present) {
      map['source_pdf_page'] = Variable<int>(sourcePdfPage.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ParagraphsCompanion(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('chapterId: $chapterId, ')
          ..write('index: $index, ')
          ..write('content: $content, ')
          ..write('sourcePdfPage: $sourcePdfPage, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $KnownWordsTable extends KnownWords
    with TableInfo<$KnownWordsTable, KnownWord> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $KnownWordsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _lemmaMeta = const VerificationMeta('lemma');
  @override
  late final GeneratedColumn<String> lemma = GeneratedColumn<String>(
    'lemma',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _markedAtMeta = const VerificationMeta(
    'markedAt',
  );
  @override
  late final GeneratedColumn<DateTime> markedAt = GeneratedColumn<DateTime>(
    'marked_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [lemma, markedAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'known_words';
  @override
  VerificationContext validateIntegrity(
    Insertable<KnownWord> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('lemma')) {
      context.handle(
        _lemmaMeta,
        lemma.isAcceptableOrUnknown(data['lemma']!, _lemmaMeta),
      );
    } else if (isInserting) {
      context.missing(_lemmaMeta);
    }
    if (data.containsKey('marked_at')) {
      context.handle(
        _markedAtMeta,
        markedAt.isAcceptableOrUnknown(data['marked_at']!, _markedAtMeta),
      );
    } else if (isInserting) {
      context.missing(_markedAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {lemma};
  @override
  KnownWord map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return KnownWord(
      lemma: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}lemma'],
      )!,
      markedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}marked_at'],
      )!,
    );
  }

  @override
  $KnownWordsTable createAlias(String alias) {
    return $KnownWordsTable(attachedDatabase, alias);
  }
}

class KnownWord extends DataClass implements Insertable<KnownWord> {
  final String lemma;
  final DateTime markedAt;
  const KnownWord({required this.lemma, required this.markedAt});
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['lemma'] = Variable<String>(lemma);
    map['marked_at'] = Variable<DateTime>(markedAt);
    return map;
  }

  KnownWordsCompanion toCompanion(bool nullToAbsent) {
    return KnownWordsCompanion(lemma: Value(lemma), markedAt: Value(markedAt));
  }

  factory KnownWord.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return KnownWord(
      lemma: serializer.fromJson<String>(json['lemma']),
      markedAt: serializer.fromJson<DateTime>(json['markedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'lemma': serializer.toJson<String>(lemma),
      'markedAt': serializer.toJson<DateTime>(markedAt),
    };
  }

  KnownWord copyWith({String? lemma, DateTime? markedAt}) => KnownWord(
    lemma: lemma ?? this.lemma,
    markedAt: markedAt ?? this.markedAt,
  );
  KnownWord copyWithCompanion(KnownWordsCompanion data) {
    return KnownWord(
      lemma: data.lemma.present ? data.lemma.value : this.lemma,
      markedAt: data.markedAt.present ? data.markedAt.value : this.markedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('KnownWord(')
          ..write('lemma: $lemma, ')
          ..write('markedAt: $markedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(lemma, markedAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is KnownWord &&
          other.lemma == this.lemma &&
          other.markedAt == this.markedAt);
}

class KnownWordsCompanion extends UpdateCompanion<KnownWord> {
  final Value<String> lemma;
  final Value<DateTime> markedAt;
  final Value<int> rowid;
  const KnownWordsCompanion({
    this.lemma = const Value.absent(),
    this.markedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  KnownWordsCompanion.insert({
    required String lemma,
    required DateTime markedAt,
    this.rowid = const Value.absent(),
  }) : lemma = Value(lemma),
       markedAt = Value(markedAt);
  static Insertable<KnownWord> custom({
    Expression<String>? lemma,
    Expression<DateTime>? markedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (lemma != null) 'lemma': lemma,
      if (markedAt != null) 'marked_at': markedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  KnownWordsCompanion copyWith({
    Value<String>? lemma,
    Value<DateTime>? markedAt,
    Value<int>? rowid,
  }) {
    return KnownWordsCompanion(
      lemma: lemma ?? this.lemma,
      markedAt: markedAt ?? this.markedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (lemma.present) {
      map['lemma'] = Variable<String>(lemma.value);
    }
    if (markedAt.present) {
      map['marked_at'] = Variable<DateTime>(markedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('KnownWordsCompanion(')
          ..write('lemma: $lemma, ')
          ..write('markedAt: $markedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $VocabEntriesTable extends VocabEntries
    with TableInfo<$VocabEntriesTable, VocabEntry> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $VocabEntriesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lemmaMeta = const VerificationMeta('lemma');
  @override
  late final GeneratedColumn<String> lemma = GeneratedColumn<String>(
    'lemma',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _surfaceMeta = const VerificationMeta(
    'surface',
  );
  @override
  late final GeneratedColumn<String> surface = GeneratedColumn<String>(
    'surface',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sentenceMeta = const VerificationMeta(
    'sentence',
  );
  @override
  late final GeneratedColumn<String> sentence = GeneratedColumn<String>(
    'sentence',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bookIdMeta = const VerificationMeta('bookId');
  @override
  late final GeneratedColumn<String> bookId = GeneratedColumn<String>(
    'book_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _paragraphIdMeta = const VerificationMeta(
    'paragraphId',
  );
  @override
  late final GeneratedColumn<String> paragraphId = GeneratedColumn<String>(
    'paragraph_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dictSenseMeta = const VerificationMeta(
    'dictSense',
  );
  @override
  late final GeneratedColumn<String> dictSense = GeneratedColumn<String>(
    'dict_sense',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _contextSenseMeta = const VerificationMeta(
    'contextSense',
  );
  @override
  late final GeneratedColumn<String> contextSense = GeneratedColumn<String>(
    'context_sense',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _senseSourceMeta = const VerificationMeta(
    'senseSource',
  );
  @override
  late final GeneratedColumn<String> senseSource = GeneratedColumn<String>(
    'sense_source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant<String>(VocabSenseSource.none),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _statusMeta = const VerificationMeta('status');
  @override
  late final GeneratedColumn<String> status = GeneratedColumn<String>(
    'status',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant<String>(VocabStatus.learning),
  );
  static const VerificationMeta _masteredAtMeta = const VerificationMeta(
    'masteredAt',
  );
  @override
  late final GeneratedColumn<DateTime> masteredAt = GeneratedColumn<DateTime>(
    'mastered_at',
    aliasedName,
    true,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: false,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    lemma,
    surface,
    sentence,
    bookId,
    paragraphId,
    dictSense,
    contextSense,
    senseSource,
    createdAt,
    status,
    masteredAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'vocab_entries';
  @override
  VerificationContext validateIntegrity(
    Insertable<VocabEntry> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('lemma')) {
      context.handle(
        _lemmaMeta,
        lemma.isAcceptableOrUnknown(data['lemma']!, _lemmaMeta),
      );
    } else if (isInserting) {
      context.missing(_lemmaMeta);
    }
    if (data.containsKey('surface')) {
      context.handle(
        _surfaceMeta,
        surface.isAcceptableOrUnknown(data['surface']!, _surfaceMeta),
      );
    } else if (isInserting) {
      context.missing(_surfaceMeta);
    }
    if (data.containsKey('sentence')) {
      context.handle(
        _sentenceMeta,
        sentence.isAcceptableOrUnknown(data['sentence']!, _sentenceMeta),
      );
    } else if (isInserting) {
      context.missing(_sentenceMeta);
    }
    if (data.containsKey('book_id')) {
      context.handle(
        _bookIdMeta,
        bookId.isAcceptableOrUnknown(data['book_id']!, _bookIdMeta),
      );
    } else if (isInserting) {
      context.missing(_bookIdMeta);
    }
    if (data.containsKey('paragraph_id')) {
      context.handle(
        _paragraphIdMeta,
        paragraphId.isAcceptableOrUnknown(
          data['paragraph_id']!,
          _paragraphIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_paragraphIdMeta);
    }
    if (data.containsKey('dict_sense')) {
      context.handle(
        _dictSenseMeta,
        dictSense.isAcceptableOrUnknown(data['dict_sense']!, _dictSenseMeta),
      );
    } else if (isInserting) {
      context.missing(_dictSenseMeta);
    }
    if (data.containsKey('context_sense')) {
      context.handle(
        _contextSenseMeta,
        contextSense.isAcceptableOrUnknown(
          data['context_sense']!,
          _contextSenseMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_contextSenseMeta);
    }
    if (data.containsKey('sense_source')) {
      context.handle(
        _senseSourceMeta,
        senseSource.isAcceptableOrUnknown(
          data['sense_source']!,
          _senseSourceMeta,
        ),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    if (data.containsKey('status')) {
      context.handle(
        _statusMeta,
        status.isAcceptableOrUnknown(data['status']!, _statusMeta),
      );
    }
    if (data.containsKey('mastered_at')) {
      context.handle(
        _masteredAtMeta,
        masteredAt.isAcceptableOrUnknown(data['mastered_at']!, _masteredAtMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  VocabEntry map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return VocabEntry(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      lemma: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}lemma'],
      )!,
      surface: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}surface'],
      )!,
      sentence: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sentence'],
      )!,
      bookId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}book_id'],
      )!,
      paragraphId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}paragraph_id'],
      )!,
      dictSense: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}dict_sense'],
      )!,
      contextSense: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}context_sense'],
      )!,
      senseSource: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sense_source'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
      status: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}status'],
      )!,
      masteredAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}mastered_at'],
      ),
    );
  }

  @override
  $VocabEntriesTable createAlias(String alias) {
    return $VocabEntriesTable(attachedDatabase, alias);
  }
}

class VocabEntry extends DataClass implements Insertable<VocabEntry> {
  final String id;
  final String lemma;
  final String surface;
  final String sentence;
  final String bookId;
  final String paragraphId;
  final String dictSense;
  final String contextSense;
  final String senseSource;
  final DateTime createdAt;
  final String status;
  final DateTime? masteredAt;
  const VocabEntry({
    required this.id,
    required this.lemma,
    required this.surface,
    required this.sentence,
    required this.bookId,
    required this.paragraphId,
    required this.dictSense,
    required this.contextSense,
    required this.senseSource,
    required this.createdAt,
    required this.status,
    this.masteredAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['lemma'] = Variable<String>(lemma);
    map['surface'] = Variable<String>(surface);
    map['sentence'] = Variable<String>(sentence);
    map['book_id'] = Variable<String>(bookId);
    map['paragraph_id'] = Variable<String>(paragraphId);
    map['dict_sense'] = Variable<String>(dictSense);
    map['context_sense'] = Variable<String>(contextSense);
    map['sense_source'] = Variable<String>(senseSource);
    map['created_at'] = Variable<DateTime>(createdAt);
    map['status'] = Variable<String>(status);
    if (!nullToAbsent || masteredAt != null) {
      map['mastered_at'] = Variable<DateTime>(masteredAt);
    }
    return map;
  }

  VocabEntriesCompanion toCompanion(bool nullToAbsent) {
    return VocabEntriesCompanion(
      id: Value(id),
      lemma: Value(lemma),
      surface: Value(surface),
      sentence: Value(sentence),
      bookId: Value(bookId),
      paragraphId: Value(paragraphId),
      dictSense: Value(dictSense),
      contextSense: Value(contextSense),
      senseSource: Value(senseSource),
      createdAt: Value(createdAt),
      status: Value(status),
      masteredAt: masteredAt == null && nullToAbsent
          ? const Value.absent()
          : Value(masteredAt),
    );
  }

  factory VocabEntry.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return VocabEntry(
      id: serializer.fromJson<String>(json['id']),
      lemma: serializer.fromJson<String>(json['lemma']),
      surface: serializer.fromJson<String>(json['surface']),
      sentence: serializer.fromJson<String>(json['sentence']),
      bookId: serializer.fromJson<String>(json['bookId']),
      paragraphId: serializer.fromJson<String>(json['paragraphId']),
      dictSense: serializer.fromJson<String>(json['dictSense']),
      contextSense: serializer.fromJson<String>(json['contextSense']),
      senseSource: serializer.fromJson<String>(json['senseSource']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
      status: serializer.fromJson<String>(json['status']),
      masteredAt: serializer.fromJson<DateTime?>(json['masteredAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'lemma': serializer.toJson<String>(lemma),
      'surface': serializer.toJson<String>(surface),
      'sentence': serializer.toJson<String>(sentence),
      'bookId': serializer.toJson<String>(bookId),
      'paragraphId': serializer.toJson<String>(paragraphId),
      'dictSense': serializer.toJson<String>(dictSense),
      'contextSense': serializer.toJson<String>(contextSense),
      'senseSource': serializer.toJson<String>(senseSource),
      'createdAt': serializer.toJson<DateTime>(createdAt),
      'status': serializer.toJson<String>(status),
      'masteredAt': serializer.toJson<DateTime?>(masteredAt),
    };
  }

  VocabEntry copyWith({
    String? id,
    String? lemma,
    String? surface,
    String? sentence,
    String? bookId,
    String? paragraphId,
    String? dictSense,
    String? contextSense,
    String? senseSource,
    DateTime? createdAt,
    String? status,
    Value<DateTime?> masteredAt = const Value.absent(),
  }) => VocabEntry(
    id: id ?? this.id,
    lemma: lemma ?? this.lemma,
    surface: surface ?? this.surface,
    sentence: sentence ?? this.sentence,
    bookId: bookId ?? this.bookId,
    paragraphId: paragraphId ?? this.paragraphId,
    dictSense: dictSense ?? this.dictSense,
    contextSense: contextSense ?? this.contextSense,
    senseSource: senseSource ?? this.senseSource,
    createdAt: createdAt ?? this.createdAt,
    status: status ?? this.status,
    masteredAt: masteredAt.present ? masteredAt.value : this.masteredAt,
  );
  VocabEntry copyWithCompanion(VocabEntriesCompanion data) {
    return VocabEntry(
      id: data.id.present ? data.id.value : this.id,
      lemma: data.lemma.present ? data.lemma.value : this.lemma,
      surface: data.surface.present ? data.surface.value : this.surface,
      sentence: data.sentence.present ? data.sentence.value : this.sentence,
      bookId: data.bookId.present ? data.bookId.value : this.bookId,
      paragraphId: data.paragraphId.present
          ? data.paragraphId.value
          : this.paragraphId,
      dictSense: data.dictSense.present ? data.dictSense.value : this.dictSense,
      contextSense: data.contextSense.present
          ? data.contextSense.value
          : this.contextSense,
      senseSource: data.senseSource.present
          ? data.senseSource.value
          : this.senseSource,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
      status: data.status.present ? data.status.value : this.status,
      masteredAt: data.masteredAt.present
          ? data.masteredAt.value
          : this.masteredAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('VocabEntry(')
          ..write('id: $id, ')
          ..write('lemma: $lemma, ')
          ..write('surface: $surface, ')
          ..write('sentence: $sentence, ')
          ..write('bookId: $bookId, ')
          ..write('paragraphId: $paragraphId, ')
          ..write('dictSense: $dictSense, ')
          ..write('contextSense: $contextSense, ')
          ..write('senseSource: $senseSource, ')
          ..write('createdAt: $createdAt, ')
          ..write('status: $status, ')
          ..write('masteredAt: $masteredAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    lemma,
    surface,
    sentence,
    bookId,
    paragraphId,
    dictSense,
    contextSense,
    senseSource,
    createdAt,
    status,
    masteredAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is VocabEntry &&
          other.id == this.id &&
          other.lemma == this.lemma &&
          other.surface == this.surface &&
          other.sentence == this.sentence &&
          other.bookId == this.bookId &&
          other.paragraphId == this.paragraphId &&
          other.dictSense == this.dictSense &&
          other.contextSense == this.contextSense &&
          other.senseSource == this.senseSource &&
          other.createdAt == this.createdAt &&
          other.status == this.status &&
          other.masteredAt == this.masteredAt);
}

class VocabEntriesCompanion extends UpdateCompanion<VocabEntry> {
  final Value<String> id;
  final Value<String> lemma;
  final Value<String> surface;
  final Value<String> sentence;
  final Value<String> bookId;
  final Value<String> paragraphId;
  final Value<String> dictSense;
  final Value<String> contextSense;
  final Value<String> senseSource;
  final Value<DateTime> createdAt;
  final Value<String> status;
  final Value<DateTime?> masteredAt;
  final Value<int> rowid;
  const VocabEntriesCompanion({
    this.id = const Value.absent(),
    this.lemma = const Value.absent(),
    this.surface = const Value.absent(),
    this.sentence = const Value.absent(),
    this.bookId = const Value.absent(),
    this.paragraphId = const Value.absent(),
    this.dictSense = const Value.absent(),
    this.contextSense = const Value.absent(),
    this.senseSource = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.status = const Value.absent(),
    this.masteredAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  VocabEntriesCompanion.insert({
    required String id,
    required String lemma,
    required String surface,
    required String sentence,
    required String bookId,
    required String paragraphId,
    required String dictSense,
    required String contextSense,
    this.senseSource = const Value.absent(),
    required DateTime createdAt,
    this.status = const Value.absent(),
    this.masteredAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       lemma = Value(lemma),
       surface = Value(surface),
       sentence = Value(sentence),
       bookId = Value(bookId),
       paragraphId = Value(paragraphId),
       dictSense = Value(dictSense),
       contextSense = Value(contextSense),
       createdAt = Value(createdAt);
  static Insertable<VocabEntry> custom({
    Expression<String>? id,
    Expression<String>? lemma,
    Expression<String>? surface,
    Expression<String>? sentence,
    Expression<String>? bookId,
    Expression<String>? paragraphId,
    Expression<String>? dictSense,
    Expression<String>? contextSense,
    Expression<String>? senseSource,
    Expression<DateTime>? createdAt,
    Expression<String>? status,
    Expression<DateTime>? masteredAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (lemma != null) 'lemma': lemma,
      if (surface != null) 'surface': surface,
      if (sentence != null) 'sentence': sentence,
      if (bookId != null) 'book_id': bookId,
      if (paragraphId != null) 'paragraph_id': paragraphId,
      if (dictSense != null) 'dict_sense': dictSense,
      if (contextSense != null) 'context_sense': contextSense,
      if (senseSource != null) 'sense_source': senseSource,
      if (createdAt != null) 'created_at': createdAt,
      if (status != null) 'status': status,
      if (masteredAt != null) 'mastered_at': masteredAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  VocabEntriesCompanion copyWith({
    Value<String>? id,
    Value<String>? lemma,
    Value<String>? surface,
    Value<String>? sentence,
    Value<String>? bookId,
    Value<String>? paragraphId,
    Value<String>? dictSense,
    Value<String>? contextSense,
    Value<String>? senseSource,
    Value<DateTime>? createdAt,
    Value<String>? status,
    Value<DateTime?>? masteredAt,
    Value<int>? rowid,
  }) {
    return VocabEntriesCompanion(
      id: id ?? this.id,
      lemma: lemma ?? this.lemma,
      surface: surface ?? this.surface,
      sentence: sentence ?? this.sentence,
      bookId: bookId ?? this.bookId,
      paragraphId: paragraphId ?? this.paragraphId,
      dictSense: dictSense ?? this.dictSense,
      contextSense: contextSense ?? this.contextSense,
      senseSource: senseSource ?? this.senseSource,
      createdAt: createdAt ?? this.createdAt,
      status: status ?? this.status,
      masteredAt: masteredAt ?? this.masteredAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (lemma.present) {
      map['lemma'] = Variable<String>(lemma.value);
    }
    if (surface.present) {
      map['surface'] = Variable<String>(surface.value);
    }
    if (sentence.present) {
      map['sentence'] = Variable<String>(sentence.value);
    }
    if (bookId.present) {
      map['book_id'] = Variable<String>(bookId.value);
    }
    if (paragraphId.present) {
      map['paragraph_id'] = Variable<String>(paragraphId.value);
    }
    if (dictSense.present) {
      map['dict_sense'] = Variable<String>(dictSense.value);
    }
    if (contextSense.present) {
      map['context_sense'] = Variable<String>(contextSense.value);
    }
    if (senseSource.present) {
      map['sense_source'] = Variable<String>(senseSource.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (status.present) {
      map['status'] = Variable<String>(status.value);
    }
    if (masteredAt.present) {
      map['mastered_at'] = Variable<DateTime>(masteredAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('VocabEntriesCompanion(')
          ..write('id: $id, ')
          ..write('lemma: $lemma, ')
          ..write('surface: $surface, ')
          ..write('sentence: $sentence, ')
          ..write('bookId: $bookId, ')
          ..write('paragraphId: $paragraphId, ')
          ..write('dictSense: $dictSense, ')
          ..write('contextSense: $contextSense, ')
          ..write('senseSource: $senseSource, ')
          ..write('createdAt: $createdAt, ')
          ..write('status: $status, ')
          ..write('masteredAt: $masteredAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $VocabContextsTable extends VocabContexts
    with TableInfo<$VocabContextsTable, VocabContext> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $VocabContextsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _vocabIdMeta = const VerificationMeta(
    'vocabId',
  );
  @override
  late final GeneratedColumn<String> vocabId = GeneratedColumn<String>(
    'vocab_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _surfaceMeta = const VerificationMeta(
    'surface',
  );
  @override
  late final GeneratedColumn<String> surface = GeneratedColumn<String>(
    'surface',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _sentenceMeta = const VerificationMeta(
    'sentence',
  );
  @override
  late final GeneratedColumn<String> sentence = GeneratedColumn<String>(
    'sentence',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bookIdMeta = const VerificationMeta('bookId');
  @override
  late final GeneratedColumn<String> bookId = GeneratedColumn<String>(
    'book_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bookTitleSnapshotMeta = const VerificationMeta(
    'bookTitleSnapshot',
  );
  @override
  late final GeneratedColumn<String> bookTitleSnapshot =
      GeneratedColumn<String>(
        'book_title_snapshot',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant<String>(''),
      );
  static const VerificationMeta _paragraphIdMeta = const VerificationMeta(
    'paragraphId',
  );
  @override
  late final GeneratedColumn<String> paragraphId = GeneratedColumn<String>(
    'paragraph_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _contextSenseMeta = const VerificationMeta(
    'contextSense',
  );
  @override
  late final GeneratedColumn<String> contextSense = GeneratedColumn<String>(
    'context_sense',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _senseSourceMeta = const VerificationMeta(
    'senseSource',
  );
  @override
  late final GeneratedColumn<String> senseSource = GeneratedColumn<String>(
    'sense_source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant<String>(VocabSenseSource.none),
  );
  static const VerificationMeta _isPrimaryMeta = const VerificationMeta(
    'isPrimary',
  );
  @override
  late final GeneratedColumn<bool> isPrimary = GeneratedColumn<bool>(
    'is_primary',
    aliasedName,
    false,
    type: DriftSqlType.bool,
    requiredDuringInsert: false,
    defaultConstraints: GeneratedColumn.constraintIsAlways(
      'CHECK ("is_primary" IN (0, 1))',
    ),
    defaultValue: const Constant<bool>(false),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    vocabId,
    surface,
    sentence,
    bookId,
    bookTitleSnapshot,
    paragraphId,
    contextSense,
    senseSource,
    isPrimary,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'vocab_contexts';
  @override
  VerificationContext validateIntegrity(
    Insertable<VocabContext> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('vocab_id')) {
      context.handle(
        _vocabIdMeta,
        vocabId.isAcceptableOrUnknown(data['vocab_id']!, _vocabIdMeta),
      );
    } else if (isInserting) {
      context.missing(_vocabIdMeta);
    }
    if (data.containsKey('surface')) {
      context.handle(
        _surfaceMeta,
        surface.isAcceptableOrUnknown(data['surface']!, _surfaceMeta),
      );
    } else if (isInserting) {
      context.missing(_surfaceMeta);
    }
    if (data.containsKey('sentence')) {
      context.handle(
        _sentenceMeta,
        sentence.isAcceptableOrUnknown(data['sentence']!, _sentenceMeta),
      );
    } else if (isInserting) {
      context.missing(_sentenceMeta);
    }
    if (data.containsKey('book_id')) {
      context.handle(
        _bookIdMeta,
        bookId.isAcceptableOrUnknown(data['book_id']!, _bookIdMeta),
      );
    } else if (isInserting) {
      context.missing(_bookIdMeta);
    }
    if (data.containsKey('book_title_snapshot')) {
      context.handle(
        _bookTitleSnapshotMeta,
        bookTitleSnapshot.isAcceptableOrUnknown(
          data['book_title_snapshot']!,
          _bookTitleSnapshotMeta,
        ),
      );
    }
    if (data.containsKey('paragraph_id')) {
      context.handle(
        _paragraphIdMeta,
        paragraphId.isAcceptableOrUnknown(
          data['paragraph_id']!,
          _paragraphIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_paragraphIdMeta);
    }
    if (data.containsKey('context_sense')) {
      context.handle(
        _contextSenseMeta,
        contextSense.isAcceptableOrUnknown(
          data['context_sense']!,
          _contextSenseMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_contextSenseMeta);
    }
    if (data.containsKey('sense_source')) {
      context.handle(
        _senseSourceMeta,
        senseSource.isAcceptableOrUnknown(
          data['sense_source']!,
          _senseSourceMeta,
        ),
      );
    }
    if (data.containsKey('is_primary')) {
      context.handle(
        _isPrimaryMeta,
        isPrimary.isAcceptableOrUnknown(data['is_primary']!, _isPrimaryMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  VocabContext map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return VocabContext(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      vocabId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}vocab_id'],
      )!,
      surface: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}surface'],
      )!,
      sentence: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sentence'],
      )!,
      bookId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}book_id'],
      )!,
      bookTitleSnapshot: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}book_title_snapshot'],
      )!,
      paragraphId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}paragraph_id'],
      )!,
      contextSense: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}context_sense'],
      )!,
      senseSource: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}sense_source'],
      )!,
      isPrimary: attachedDatabase.typeMapping.read(
        DriftSqlType.bool,
        data['${effectivePrefix}is_primary'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $VocabContextsTable createAlias(String alias) {
    return $VocabContextsTable(attachedDatabase, alias);
  }
}

class VocabContext extends DataClass implements Insertable<VocabContext> {
  final String id;
  final String vocabId;
  final String surface;
  final String sentence;
  final String bookId;
  final String bookTitleSnapshot;
  final String paragraphId;
  final String contextSense;
  final String senseSource;
  final bool isPrimary;
  final DateTime createdAt;
  const VocabContext({
    required this.id,
    required this.vocabId,
    required this.surface,
    required this.sentence,
    required this.bookId,
    required this.bookTitleSnapshot,
    required this.paragraphId,
    required this.contextSense,
    required this.senseSource,
    required this.isPrimary,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['vocab_id'] = Variable<String>(vocabId);
    map['surface'] = Variable<String>(surface);
    map['sentence'] = Variable<String>(sentence);
    map['book_id'] = Variable<String>(bookId);
    map['book_title_snapshot'] = Variable<String>(bookTitleSnapshot);
    map['paragraph_id'] = Variable<String>(paragraphId);
    map['context_sense'] = Variable<String>(contextSense);
    map['sense_source'] = Variable<String>(senseSource);
    map['is_primary'] = Variable<bool>(isPrimary);
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  VocabContextsCompanion toCompanion(bool nullToAbsent) {
    return VocabContextsCompanion(
      id: Value(id),
      vocabId: Value(vocabId),
      surface: Value(surface),
      sentence: Value(sentence),
      bookId: Value(bookId),
      bookTitleSnapshot: Value(bookTitleSnapshot),
      paragraphId: Value(paragraphId),
      contextSense: Value(contextSense),
      senseSource: Value(senseSource),
      isPrimary: Value(isPrimary),
      createdAt: Value(createdAt),
    );
  }

  factory VocabContext.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return VocabContext(
      id: serializer.fromJson<String>(json['id']),
      vocabId: serializer.fromJson<String>(json['vocabId']),
      surface: serializer.fromJson<String>(json['surface']),
      sentence: serializer.fromJson<String>(json['sentence']),
      bookId: serializer.fromJson<String>(json['bookId']),
      bookTitleSnapshot: serializer.fromJson<String>(json['bookTitleSnapshot']),
      paragraphId: serializer.fromJson<String>(json['paragraphId']),
      contextSense: serializer.fromJson<String>(json['contextSense']),
      senseSource: serializer.fromJson<String>(json['senseSource']),
      isPrimary: serializer.fromJson<bool>(json['isPrimary']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'vocabId': serializer.toJson<String>(vocabId),
      'surface': serializer.toJson<String>(surface),
      'sentence': serializer.toJson<String>(sentence),
      'bookId': serializer.toJson<String>(bookId),
      'bookTitleSnapshot': serializer.toJson<String>(bookTitleSnapshot),
      'paragraphId': serializer.toJson<String>(paragraphId),
      'contextSense': serializer.toJson<String>(contextSense),
      'senseSource': serializer.toJson<String>(senseSource),
      'isPrimary': serializer.toJson<bool>(isPrimary),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  VocabContext copyWith({
    String? id,
    String? vocabId,
    String? surface,
    String? sentence,
    String? bookId,
    String? bookTitleSnapshot,
    String? paragraphId,
    String? contextSense,
    String? senseSource,
    bool? isPrimary,
    DateTime? createdAt,
  }) => VocabContext(
    id: id ?? this.id,
    vocabId: vocabId ?? this.vocabId,
    surface: surface ?? this.surface,
    sentence: sentence ?? this.sentence,
    bookId: bookId ?? this.bookId,
    bookTitleSnapshot: bookTitleSnapshot ?? this.bookTitleSnapshot,
    paragraphId: paragraphId ?? this.paragraphId,
    contextSense: contextSense ?? this.contextSense,
    senseSource: senseSource ?? this.senseSource,
    isPrimary: isPrimary ?? this.isPrimary,
    createdAt: createdAt ?? this.createdAt,
  );
  VocabContext copyWithCompanion(VocabContextsCompanion data) {
    return VocabContext(
      id: data.id.present ? data.id.value : this.id,
      vocabId: data.vocabId.present ? data.vocabId.value : this.vocabId,
      surface: data.surface.present ? data.surface.value : this.surface,
      sentence: data.sentence.present ? data.sentence.value : this.sentence,
      bookId: data.bookId.present ? data.bookId.value : this.bookId,
      bookTitleSnapshot: data.bookTitleSnapshot.present
          ? data.bookTitleSnapshot.value
          : this.bookTitleSnapshot,
      paragraphId: data.paragraphId.present
          ? data.paragraphId.value
          : this.paragraphId,
      contextSense: data.contextSense.present
          ? data.contextSense.value
          : this.contextSense,
      senseSource: data.senseSource.present
          ? data.senseSource.value
          : this.senseSource,
      isPrimary: data.isPrimary.present ? data.isPrimary.value : this.isPrimary,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('VocabContext(')
          ..write('id: $id, ')
          ..write('vocabId: $vocabId, ')
          ..write('surface: $surface, ')
          ..write('sentence: $sentence, ')
          ..write('bookId: $bookId, ')
          ..write('bookTitleSnapshot: $bookTitleSnapshot, ')
          ..write('paragraphId: $paragraphId, ')
          ..write('contextSense: $contextSense, ')
          ..write('senseSource: $senseSource, ')
          ..write('isPrimary: $isPrimary, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    vocabId,
    surface,
    sentence,
    bookId,
    bookTitleSnapshot,
    paragraphId,
    contextSense,
    senseSource,
    isPrimary,
    createdAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is VocabContext &&
          other.id == this.id &&
          other.vocabId == this.vocabId &&
          other.surface == this.surface &&
          other.sentence == this.sentence &&
          other.bookId == this.bookId &&
          other.bookTitleSnapshot == this.bookTitleSnapshot &&
          other.paragraphId == this.paragraphId &&
          other.contextSense == this.contextSense &&
          other.senseSource == this.senseSource &&
          other.isPrimary == this.isPrimary &&
          other.createdAt == this.createdAt);
}

class VocabContextsCompanion extends UpdateCompanion<VocabContext> {
  final Value<String> id;
  final Value<String> vocabId;
  final Value<String> surface;
  final Value<String> sentence;
  final Value<String> bookId;
  final Value<String> bookTitleSnapshot;
  final Value<String> paragraphId;
  final Value<String> contextSense;
  final Value<String> senseSource;
  final Value<bool> isPrimary;
  final Value<DateTime> createdAt;
  final Value<int> rowid;
  const VocabContextsCompanion({
    this.id = const Value.absent(),
    this.vocabId = const Value.absent(),
    this.surface = const Value.absent(),
    this.sentence = const Value.absent(),
    this.bookId = const Value.absent(),
    this.bookTitleSnapshot = const Value.absent(),
    this.paragraphId = const Value.absent(),
    this.contextSense = const Value.absent(),
    this.senseSource = const Value.absent(),
    this.isPrimary = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  VocabContextsCompanion.insert({
    required String id,
    required String vocabId,
    required String surface,
    required String sentence,
    required String bookId,
    this.bookTitleSnapshot = const Value.absent(),
    required String paragraphId,
    required String contextSense,
    this.senseSource = const Value.absent(),
    this.isPrimary = const Value.absent(),
    required DateTime createdAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       vocabId = Value(vocabId),
       surface = Value(surface),
       sentence = Value(sentence),
       bookId = Value(bookId),
       paragraphId = Value(paragraphId),
       contextSense = Value(contextSense),
       createdAt = Value(createdAt);
  static Insertable<VocabContext> custom({
    Expression<String>? id,
    Expression<String>? vocabId,
    Expression<String>? surface,
    Expression<String>? sentence,
    Expression<String>? bookId,
    Expression<String>? bookTitleSnapshot,
    Expression<String>? paragraphId,
    Expression<String>? contextSense,
    Expression<String>? senseSource,
    Expression<bool>? isPrimary,
    Expression<DateTime>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (vocabId != null) 'vocab_id': vocabId,
      if (surface != null) 'surface': surface,
      if (sentence != null) 'sentence': sentence,
      if (bookId != null) 'book_id': bookId,
      if (bookTitleSnapshot != null) 'book_title_snapshot': bookTitleSnapshot,
      if (paragraphId != null) 'paragraph_id': paragraphId,
      if (contextSense != null) 'context_sense': contextSense,
      if (senseSource != null) 'sense_source': senseSource,
      if (isPrimary != null) 'is_primary': isPrimary,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  VocabContextsCompanion copyWith({
    Value<String>? id,
    Value<String>? vocabId,
    Value<String>? surface,
    Value<String>? sentence,
    Value<String>? bookId,
    Value<String>? bookTitleSnapshot,
    Value<String>? paragraphId,
    Value<String>? contextSense,
    Value<String>? senseSource,
    Value<bool>? isPrimary,
    Value<DateTime>? createdAt,
    Value<int>? rowid,
  }) {
    return VocabContextsCompanion(
      id: id ?? this.id,
      vocabId: vocabId ?? this.vocabId,
      surface: surface ?? this.surface,
      sentence: sentence ?? this.sentence,
      bookId: bookId ?? this.bookId,
      bookTitleSnapshot: bookTitleSnapshot ?? this.bookTitleSnapshot,
      paragraphId: paragraphId ?? this.paragraphId,
      contextSense: contextSense ?? this.contextSense,
      senseSource: senseSource ?? this.senseSource,
      isPrimary: isPrimary ?? this.isPrimary,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (vocabId.present) {
      map['vocab_id'] = Variable<String>(vocabId.value);
    }
    if (surface.present) {
      map['surface'] = Variable<String>(surface.value);
    }
    if (sentence.present) {
      map['sentence'] = Variable<String>(sentence.value);
    }
    if (bookId.present) {
      map['book_id'] = Variable<String>(bookId.value);
    }
    if (bookTitleSnapshot.present) {
      map['book_title_snapshot'] = Variable<String>(bookTitleSnapshot.value);
    }
    if (paragraphId.present) {
      map['paragraph_id'] = Variable<String>(paragraphId.value);
    }
    if (contextSense.present) {
      map['context_sense'] = Variable<String>(contextSense.value);
    }
    if (senseSource.present) {
      map['sense_source'] = Variable<String>(senseSource.value);
    }
    if (isPrimary.present) {
      map['is_primary'] = Variable<bool>(isPrimary.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('VocabContextsCompanion(')
          ..write('id: $id, ')
          ..write('vocabId: $vocabId, ')
          ..write('surface: $surface, ')
          ..write('sentence: $sentence, ')
          ..write('bookId: $bookId, ')
          ..write('bookTitleSnapshot: $bookTitleSnapshot, ')
          ..write('paragraphId: $paragraphId, ')
          ..write('contextSense: $contextSense, ')
          ..write('senseSource: $senseSource, ')
          ..write('isPrimary: $isPrimary, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $VocabProfilesTable extends VocabProfiles
    with TableInfo<$VocabProfilesTable, VocabProfile> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $VocabProfilesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _profileIdMeta = const VerificationMeta(
    'profileId',
  );
  @override
  late final GeneratedColumn<String> profileId = GeneratedColumn<String>(
    'profile_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant<String>('local'),
  );
  static const VerificationMeta _languageMeta = const VerificationMeta(
    'language',
  );
  @override
  late final GeneratedColumn<String> language = GeneratedColumn<String>(
    'language',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant<String>('en'),
  );
  static const VerificationMeta _lemmaMeta = const VerificationMeta('lemma');
  @override
  late final GeneratedColumn<String> lemma = GeneratedColumn<String>(
    'lemma',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _surfaceMeta = const VerificationMeta(
    'surface',
  );
  @override
  late final GeneratedColumn<String> surface = GeneratedColumn<String>(
    'surface',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant<String>(''),
  );
  static const VerificationMeta _legacyVocabIdMeta = const VerificationMeta(
    'legacyVocabId',
  );
  @override
  late final GeneratedColumn<String> legacyVocabId = GeneratedColumn<String>(
    'legacy_vocab_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _lastBookIdMeta = const VerificationMeta(
    'lastBookId',
  );
  @override
  late final GeneratedColumn<String> lastBookId = GeneratedColumn<String>(
    'last_book_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant<String>(''),
  );
  static const VerificationMeta _lastBookTitleMeta = const VerificationMeta(
    'lastBookTitle',
  );
  @override
  late final GeneratedColumn<String> lastBookTitle = GeneratedColumn<String>(
    'last_book_title',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant<String>(''),
  );
  static const VerificationMeta _userStateMeta = const VerificationMeta(
    'userState',
  );
  @override
  late final GeneratedColumn<String> userState = GeneratedColumn<String>(
    'user_state',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant<String>(VocabProfileUserState.none),
  );
  static const VerificationMeta _lastActionMeta = const VerificationMeta(
    'lastAction',
  );
  @override
  late final GeneratedColumn<String> lastAction = GeneratedColumn<String>(
    'last_action',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant<String>(VocabProfileAction.none),
  );
  static const VerificationMeta _stateSourceMeta = const VerificationMeta(
    'stateSource',
  );
  @override
  late final GeneratedColumn<String> stateSource = GeneratedColumn<String>(
    'state_source',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant<String>(VocabStateSource.unknown),
  );
  static const VerificationMeta _stateUpdatedAtMeta = const VerificationMeta(
    'stateUpdatedAt',
  );
  @override
  late final GeneratedColumn<DateTime> stateUpdatedAt =
      GeneratedColumn<DateTime>(
        'state_updated_at',
        aliasedName,
        true,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _recentLookupDaysMeta = const VerificationMeta(
    'recentLookupDays',
  );
  @override
  late final GeneratedColumn<String> recentLookupDays = GeneratedColumn<String>(
    'recent_lookup_days',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant<String>(''),
  );
  static const VerificationMeta _lastLookupDayMeta = const VerificationMeta(
    'lastLookupDay',
  );
  @override
  late final GeneratedColumn<String> lastLookupDay = GeneratedColumn<String>(
    'last_lookup_day',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant<String>(''),
  );
  static const VerificationMeta _lastReviewOutcomeMeta = const VerificationMeta(
    'lastReviewOutcome',
  );
  @override
  late final GeneratedColumn<String> lastReviewOutcome =
      GeneratedColumn<String>(
        'last_review_outcome',
        aliasedName,
        false,
        type: DriftSqlType.string,
        requiredDuringInsert: false,
        defaultValue: const Constant<String>(VocabReviewOutcome.none),
      );
  static const VerificationMeta _lastReviewedAtMeta = const VerificationMeta(
    'lastReviewedAt',
  );
  @override
  late final GeneratedColumn<DateTime> lastReviewedAt =
      GeneratedColumn<DateTime>(
        'last_reviewed_at',
        aliasedName,
        true,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
      );
  static const VerificationMeta _recentFirstAttemptLapsesMeta =
      const VerificationMeta('recentFirstAttemptLapses');
  @override
  late final GeneratedColumn<int> recentFirstAttemptLapses =
      GeneratedColumn<int>(
        'recent_first_attempt_lapses',
        aliasedName,
        false,
        type: DriftSqlType.int,
        requiredDuringInsert: false,
        defaultValue: const Constant<int>(0),
      );
  static const VerificationMeta _ruleVersionMeta = const VerificationMeta(
    'ruleVersion',
  );
  @override
  late final GeneratedColumn<int> ruleVersion = GeneratedColumn<int>(
    'rule_version',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant<int>(1),
  );
  static const VerificationMeta _revisionMeta = const VerificationMeta(
    'revision',
  );
  @override
  late final GeneratedColumn<int> revision = GeneratedColumn<int>(
    'revision',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant<int>(1),
  );
  @override
  List<GeneratedColumn> get $columns => [
    profileId,
    language,
    lemma,
    surface,
    legacyVocabId,
    lastBookId,
    lastBookTitle,
    userState,
    lastAction,
    stateSource,
    stateUpdatedAt,
    recentLookupDays,
    lastLookupDay,
    lastReviewOutcome,
    lastReviewedAt,
    recentFirstAttemptLapses,
    ruleVersion,
    revision,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'vocab_profiles';
  @override
  VerificationContext validateIntegrity(
    Insertable<VocabProfile> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('profile_id')) {
      context.handle(
        _profileIdMeta,
        profileId.isAcceptableOrUnknown(data['profile_id']!, _profileIdMeta),
      );
    }
    if (data.containsKey('language')) {
      context.handle(
        _languageMeta,
        language.isAcceptableOrUnknown(data['language']!, _languageMeta),
      );
    }
    if (data.containsKey('lemma')) {
      context.handle(
        _lemmaMeta,
        lemma.isAcceptableOrUnknown(data['lemma']!, _lemmaMeta),
      );
    } else if (isInserting) {
      context.missing(_lemmaMeta);
    }
    if (data.containsKey('surface')) {
      context.handle(
        _surfaceMeta,
        surface.isAcceptableOrUnknown(data['surface']!, _surfaceMeta),
      );
    }
    if (data.containsKey('legacy_vocab_id')) {
      context.handle(
        _legacyVocabIdMeta,
        legacyVocabId.isAcceptableOrUnknown(
          data['legacy_vocab_id']!,
          _legacyVocabIdMeta,
        ),
      );
    }
    if (data.containsKey('last_book_id')) {
      context.handle(
        _lastBookIdMeta,
        lastBookId.isAcceptableOrUnknown(
          data['last_book_id']!,
          _lastBookIdMeta,
        ),
      );
    }
    if (data.containsKey('last_book_title')) {
      context.handle(
        _lastBookTitleMeta,
        lastBookTitle.isAcceptableOrUnknown(
          data['last_book_title']!,
          _lastBookTitleMeta,
        ),
      );
    }
    if (data.containsKey('user_state')) {
      context.handle(
        _userStateMeta,
        userState.isAcceptableOrUnknown(data['user_state']!, _userStateMeta),
      );
    }
    if (data.containsKey('last_action')) {
      context.handle(
        _lastActionMeta,
        lastAction.isAcceptableOrUnknown(data['last_action']!, _lastActionMeta),
      );
    }
    if (data.containsKey('state_source')) {
      context.handle(
        _stateSourceMeta,
        stateSource.isAcceptableOrUnknown(
          data['state_source']!,
          _stateSourceMeta,
        ),
      );
    }
    if (data.containsKey('state_updated_at')) {
      context.handle(
        _stateUpdatedAtMeta,
        stateUpdatedAt.isAcceptableOrUnknown(
          data['state_updated_at']!,
          _stateUpdatedAtMeta,
        ),
      );
    }
    if (data.containsKey('recent_lookup_days')) {
      context.handle(
        _recentLookupDaysMeta,
        recentLookupDays.isAcceptableOrUnknown(
          data['recent_lookup_days']!,
          _recentLookupDaysMeta,
        ),
      );
    }
    if (data.containsKey('last_lookup_day')) {
      context.handle(
        _lastLookupDayMeta,
        lastLookupDay.isAcceptableOrUnknown(
          data['last_lookup_day']!,
          _lastLookupDayMeta,
        ),
      );
    }
    if (data.containsKey('last_review_outcome')) {
      context.handle(
        _lastReviewOutcomeMeta,
        lastReviewOutcome.isAcceptableOrUnknown(
          data['last_review_outcome']!,
          _lastReviewOutcomeMeta,
        ),
      );
    }
    if (data.containsKey('last_reviewed_at')) {
      context.handle(
        _lastReviewedAtMeta,
        lastReviewedAt.isAcceptableOrUnknown(
          data['last_reviewed_at']!,
          _lastReviewedAtMeta,
        ),
      );
    }
    if (data.containsKey('recent_first_attempt_lapses')) {
      context.handle(
        _recentFirstAttemptLapsesMeta,
        recentFirstAttemptLapses.isAcceptableOrUnknown(
          data['recent_first_attempt_lapses']!,
          _recentFirstAttemptLapsesMeta,
        ),
      );
    }
    if (data.containsKey('rule_version')) {
      context.handle(
        _ruleVersionMeta,
        ruleVersion.isAcceptableOrUnknown(
          data['rule_version']!,
          _ruleVersionMeta,
        ),
      );
    }
    if (data.containsKey('revision')) {
      context.handle(
        _revisionMeta,
        revision.isAcceptableOrUnknown(data['revision']!, _revisionMeta),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {profileId, language, lemma};
  @override
  VocabProfile map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return VocabProfile(
      profileId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}profile_id'],
      )!,
      language: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}language'],
      )!,
      lemma: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}lemma'],
      )!,
      surface: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}surface'],
      )!,
      legacyVocabId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}legacy_vocab_id'],
      ),
      lastBookId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_book_id'],
      )!,
      lastBookTitle: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_book_title'],
      )!,
      userState: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}user_state'],
      )!,
      lastAction: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_action'],
      )!,
      stateSource: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}state_source'],
      )!,
      stateUpdatedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}state_updated_at'],
      ),
      recentLookupDays: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}recent_lookup_days'],
      )!,
      lastLookupDay: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_lookup_day'],
      )!,
      lastReviewOutcome: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}last_review_outcome'],
      )!,
      lastReviewedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}last_reviewed_at'],
      ),
      recentFirstAttemptLapses: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}recent_first_attempt_lapses'],
      )!,
      ruleVersion: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}rule_version'],
      )!,
      revision: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}revision'],
      )!,
    );
  }

  @override
  $VocabProfilesTable createAlias(String alias) {
    return $VocabProfilesTable(attachedDatabase, alias);
  }
}

class VocabProfile extends DataClass implements Insertable<VocabProfile> {
  final String profileId;
  final String language;
  final String lemma;
  final String surface;
  final String? legacyVocabId;
  final String lastBookId;
  final String lastBookTitle;
  final String userState;
  final String lastAction;
  final String stateSource;
  final DateTime? stateUpdatedAt;
  final String recentLookupDays;
  final String lastLookupDay;
  final String lastReviewOutcome;
  final DateTime? lastReviewedAt;
  final int recentFirstAttemptLapses;
  final int ruleVersion;
  final int revision;
  const VocabProfile({
    required this.profileId,
    required this.language,
    required this.lemma,
    required this.surface,
    this.legacyVocabId,
    required this.lastBookId,
    required this.lastBookTitle,
    required this.userState,
    required this.lastAction,
    required this.stateSource,
    this.stateUpdatedAt,
    required this.recentLookupDays,
    required this.lastLookupDay,
    required this.lastReviewOutcome,
    this.lastReviewedAt,
    required this.recentFirstAttemptLapses,
    required this.ruleVersion,
    required this.revision,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['profile_id'] = Variable<String>(profileId);
    map['language'] = Variable<String>(language);
    map['lemma'] = Variable<String>(lemma);
    map['surface'] = Variable<String>(surface);
    if (!nullToAbsent || legacyVocabId != null) {
      map['legacy_vocab_id'] = Variable<String>(legacyVocabId);
    }
    map['last_book_id'] = Variable<String>(lastBookId);
    map['last_book_title'] = Variable<String>(lastBookTitle);
    map['user_state'] = Variable<String>(userState);
    map['last_action'] = Variable<String>(lastAction);
    map['state_source'] = Variable<String>(stateSource);
    if (!nullToAbsent || stateUpdatedAt != null) {
      map['state_updated_at'] = Variable<DateTime>(stateUpdatedAt);
    }
    map['recent_lookup_days'] = Variable<String>(recentLookupDays);
    map['last_lookup_day'] = Variable<String>(lastLookupDay);
    map['last_review_outcome'] = Variable<String>(lastReviewOutcome);
    if (!nullToAbsent || lastReviewedAt != null) {
      map['last_reviewed_at'] = Variable<DateTime>(lastReviewedAt);
    }
    map['recent_first_attempt_lapses'] = Variable<int>(
      recentFirstAttemptLapses,
    );
    map['rule_version'] = Variable<int>(ruleVersion);
    map['revision'] = Variable<int>(revision);
    return map;
  }

  VocabProfilesCompanion toCompanion(bool nullToAbsent) {
    return VocabProfilesCompanion(
      profileId: Value(profileId),
      language: Value(language),
      lemma: Value(lemma),
      surface: Value(surface),
      legacyVocabId: legacyVocabId == null && nullToAbsent
          ? const Value.absent()
          : Value(legacyVocabId),
      lastBookId: Value(lastBookId),
      lastBookTitle: Value(lastBookTitle),
      userState: Value(userState),
      lastAction: Value(lastAction),
      stateSource: Value(stateSource),
      stateUpdatedAt: stateUpdatedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(stateUpdatedAt),
      recentLookupDays: Value(recentLookupDays),
      lastLookupDay: Value(lastLookupDay),
      lastReviewOutcome: Value(lastReviewOutcome),
      lastReviewedAt: lastReviewedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastReviewedAt),
      recentFirstAttemptLapses: Value(recentFirstAttemptLapses),
      ruleVersion: Value(ruleVersion),
      revision: Value(revision),
    );
  }

  factory VocabProfile.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return VocabProfile(
      profileId: serializer.fromJson<String>(json['profileId']),
      language: serializer.fromJson<String>(json['language']),
      lemma: serializer.fromJson<String>(json['lemma']),
      surface: serializer.fromJson<String>(json['surface']),
      legacyVocabId: serializer.fromJson<String?>(json['legacyVocabId']),
      lastBookId: serializer.fromJson<String>(json['lastBookId']),
      lastBookTitle: serializer.fromJson<String>(json['lastBookTitle']),
      userState: serializer.fromJson<String>(json['userState']),
      lastAction: serializer.fromJson<String>(json['lastAction']),
      stateSource: serializer.fromJson<String>(json['stateSource']),
      stateUpdatedAt: serializer.fromJson<DateTime?>(json['stateUpdatedAt']),
      recentLookupDays: serializer.fromJson<String>(json['recentLookupDays']),
      lastLookupDay: serializer.fromJson<String>(json['lastLookupDay']),
      lastReviewOutcome: serializer.fromJson<String>(json['lastReviewOutcome']),
      lastReviewedAt: serializer.fromJson<DateTime?>(json['lastReviewedAt']),
      recentFirstAttemptLapses: serializer.fromJson<int>(
        json['recentFirstAttemptLapses'],
      ),
      ruleVersion: serializer.fromJson<int>(json['ruleVersion']),
      revision: serializer.fromJson<int>(json['revision']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'profileId': serializer.toJson<String>(profileId),
      'language': serializer.toJson<String>(language),
      'lemma': serializer.toJson<String>(lemma),
      'surface': serializer.toJson<String>(surface),
      'legacyVocabId': serializer.toJson<String?>(legacyVocabId),
      'lastBookId': serializer.toJson<String>(lastBookId),
      'lastBookTitle': serializer.toJson<String>(lastBookTitle),
      'userState': serializer.toJson<String>(userState),
      'lastAction': serializer.toJson<String>(lastAction),
      'stateSource': serializer.toJson<String>(stateSource),
      'stateUpdatedAt': serializer.toJson<DateTime?>(stateUpdatedAt),
      'recentLookupDays': serializer.toJson<String>(recentLookupDays),
      'lastLookupDay': serializer.toJson<String>(lastLookupDay),
      'lastReviewOutcome': serializer.toJson<String>(lastReviewOutcome),
      'lastReviewedAt': serializer.toJson<DateTime?>(lastReviewedAt),
      'recentFirstAttemptLapses': serializer.toJson<int>(
        recentFirstAttemptLapses,
      ),
      'ruleVersion': serializer.toJson<int>(ruleVersion),
      'revision': serializer.toJson<int>(revision),
    };
  }

  VocabProfile copyWith({
    String? profileId,
    String? language,
    String? lemma,
    String? surface,
    Value<String?> legacyVocabId = const Value.absent(),
    String? lastBookId,
    String? lastBookTitle,
    String? userState,
    String? lastAction,
    String? stateSource,
    Value<DateTime?> stateUpdatedAt = const Value.absent(),
    String? recentLookupDays,
    String? lastLookupDay,
    String? lastReviewOutcome,
    Value<DateTime?> lastReviewedAt = const Value.absent(),
    int? recentFirstAttemptLapses,
    int? ruleVersion,
    int? revision,
  }) => VocabProfile(
    profileId: profileId ?? this.profileId,
    language: language ?? this.language,
    lemma: lemma ?? this.lemma,
    surface: surface ?? this.surface,
    legacyVocabId: legacyVocabId.present
        ? legacyVocabId.value
        : this.legacyVocabId,
    lastBookId: lastBookId ?? this.lastBookId,
    lastBookTitle: lastBookTitle ?? this.lastBookTitle,
    userState: userState ?? this.userState,
    lastAction: lastAction ?? this.lastAction,
    stateSource: stateSource ?? this.stateSource,
    stateUpdatedAt: stateUpdatedAt.present
        ? stateUpdatedAt.value
        : this.stateUpdatedAt,
    recentLookupDays: recentLookupDays ?? this.recentLookupDays,
    lastLookupDay: lastLookupDay ?? this.lastLookupDay,
    lastReviewOutcome: lastReviewOutcome ?? this.lastReviewOutcome,
    lastReviewedAt: lastReviewedAt.present
        ? lastReviewedAt.value
        : this.lastReviewedAt,
    recentFirstAttemptLapses:
        recentFirstAttemptLapses ?? this.recentFirstAttemptLapses,
    ruleVersion: ruleVersion ?? this.ruleVersion,
    revision: revision ?? this.revision,
  );
  VocabProfile copyWithCompanion(VocabProfilesCompanion data) {
    return VocabProfile(
      profileId: data.profileId.present ? data.profileId.value : this.profileId,
      language: data.language.present ? data.language.value : this.language,
      lemma: data.lemma.present ? data.lemma.value : this.lemma,
      surface: data.surface.present ? data.surface.value : this.surface,
      legacyVocabId: data.legacyVocabId.present
          ? data.legacyVocabId.value
          : this.legacyVocabId,
      lastBookId: data.lastBookId.present
          ? data.lastBookId.value
          : this.lastBookId,
      lastBookTitle: data.lastBookTitle.present
          ? data.lastBookTitle.value
          : this.lastBookTitle,
      userState: data.userState.present ? data.userState.value : this.userState,
      lastAction: data.lastAction.present
          ? data.lastAction.value
          : this.lastAction,
      stateSource: data.stateSource.present
          ? data.stateSource.value
          : this.stateSource,
      stateUpdatedAt: data.stateUpdatedAt.present
          ? data.stateUpdatedAt.value
          : this.stateUpdatedAt,
      recentLookupDays: data.recentLookupDays.present
          ? data.recentLookupDays.value
          : this.recentLookupDays,
      lastLookupDay: data.lastLookupDay.present
          ? data.lastLookupDay.value
          : this.lastLookupDay,
      lastReviewOutcome: data.lastReviewOutcome.present
          ? data.lastReviewOutcome.value
          : this.lastReviewOutcome,
      lastReviewedAt: data.lastReviewedAt.present
          ? data.lastReviewedAt.value
          : this.lastReviewedAt,
      recentFirstAttemptLapses: data.recentFirstAttemptLapses.present
          ? data.recentFirstAttemptLapses.value
          : this.recentFirstAttemptLapses,
      ruleVersion: data.ruleVersion.present
          ? data.ruleVersion.value
          : this.ruleVersion,
      revision: data.revision.present ? data.revision.value : this.revision,
    );
  }

  @override
  String toString() {
    return (StringBuffer('VocabProfile(')
          ..write('profileId: $profileId, ')
          ..write('language: $language, ')
          ..write('lemma: $lemma, ')
          ..write('surface: $surface, ')
          ..write('legacyVocabId: $legacyVocabId, ')
          ..write('lastBookId: $lastBookId, ')
          ..write('lastBookTitle: $lastBookTitle, ')
          ..write('userState: $userState, ')
          ..write('lastAction: $lastAction, ')
          ..write('stateSource: $stateSource, ')
          ..write('stateUpdatedAt: $stateUpdatedAt, ')
          ..write('recentLookupDays: $recentLookupDays, ')
          ..write('lastLookupDay: $lastLookupDay, ')
          ..write('lastReviewOutcome: $lastReviewOutcome, ')
          ..write('lastReviewedAt: $lastReviewedAt, ')
          ..write('recentFirstAttemptLapses: $recentFirstAttemptLapses, ')
          ..write('ruleVersion: $ruleVersion, ')
          ..write('revision: $revision')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    profileId,
    language,
    lemma,
    surface,
    legacyVocabId,
    lastBookId,
    lastBookTitle,
    userState,
    lastAction,
    stateSource,
    stateUpdatedAt,
    recentLookupDays,
    lastLookupDay,
    lastReviewOutcome,
    lastReviewedAt,
    recentFirstAttemptLapses,
    ruleVersion,
    revision,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is VocabProfile &&
          other.profileId == this.profileId &&
          other.language == this.language &&
          other.lemma == this.lemma &&
          other.surface == this.surface &&
          other.legacyVocabId == this.legacyVocabId &&
          other.lastBookId == this.lastBookId &&
          other.lastBookTitle == this.lastBookTitle &&
          other.userState == this.userState &&
          other.lastAction == this.lastAction &&
          other.stateSource == this.stateSource &&
          other.stateUpdatedAt == this.stateUpdatedAt &&
          other.recentLookupDays == this.recentLookupDays &&
          other.lastLookupDay == this.lastLookupDay &&
          other.lastReviewOutcome == this.lastReviewOutcome &&
          other.lastReviewedAt == this.lastReviewedAt &&
          other.recentFirstAttemptLapses == this.recentFirstAttemptLapses &&
          other.ruleVersion == this.ruleVersion &&
          other.revision == this.revision);
}

class VocabProfilesCompanion extends UpdateCompanion<VocabProfile> {
  final Value<String> profileId;
  final Value<String> language;
  final Value<String> lemma;
  final Value<String> surface;
  final Value<String?> legacyVocabId;
  final Value<String> lastBookId;
  final Value<String> lastBookTitle;
  final Value<String> userState;
  final Value<String> lastAction;
  final Value<String> stateSource;
  final Value<DateTime?> stateUpdatedAt;
  final Value<String> recentLookupDays;
  final Value<String> lastLookupDay;
  final Value<String> lastReviewOutcome;
  final Value<DateTime?> lastReviewedAt;
  final Value<int> recentFirstAttemptLapses;
  final Value<int> ruleVersion;
  final Value<int> revision;
  final Value<int> rowid;
  const VocabProfilesCompanion({
    this.profileId = const Value.absent(),
    this.language = const Value.absent(),
    this.lemma = const Value.absent(),
    this.surface = const Value.absent(),
    this.legacyVocabId = const Value.absent(),
    this.lastBookId = const Value.absent(),
    this.lastBookTitle = const Value.absent(),
    this.userState = const Value.absent(),
    this.lastAction = const Value.absent(),
    this.stateSource = const Value.absent(),
    this.stateUpdatedAt = const Value.absent(),
    this.recentLookupDays = const Value.absent(),
    this.lastLookupDay = const Value.absent(),
    this.lastReviewOutcome = const Value.absent(),
    this.lastReviewedAt = const Value.absent(),
    this.recentFirstAttemptLapses = const Value.absent(),
    this.ruleVersion = const Value.absent(),
    this.revision = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  VocabProfilesCompanion.insert({
    this.profileId = const Value.absent(),
    this.language = const Value.absent(),
    required String lemma,
    this.surface = const Value.absent(),
    this.legacyVocabId = const Value.absent(),
    this.lastBookId = const Value.absent(),
    this.lastBookTitle = const Value.absent(),
    this.userState = const Value.absent(),
    this.lastAction = const Value.absent(),
    this.stateSource = const Value.absent(),
    this.stateUpdatedAt = const Value.absent(),
    this.recentLookupDays = const Value.absent(),
    this.lastLookupDay = const Value.absent(),
    this.lastReviewOutcome = const Value.absent(),
    this.lastReviewedAt = const Value.absent(),
    this.recentFirstAttemptLapses = const Value.absent(),
    this.ruleVersion = const Value.absent(),
    this.revision = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : lemma = Value(lemma);
  static Insertable<VocabProfile> custom({
    Expression<String>? profileId,
    Expression<String>? language,
    Expression<String>? lemma,
    Expression<String>? surface,
    Expression<String>? legacyVocabId,
    Expression<String>? lastBookId,
    Expression<String>? lastBookTitle,
    Expression<String>? userState,
    Expression<String>? lastAction,
    Expression<String>? stateSource,
    Expression<DateTime>? stateUpdatedAt,
    Expression<String>? recentLookupDays,
    Expression<String>? lastLookupDay,
    Expression<String>? lastReviewOutcome,
    Expression<DateTime>? lastReviewedAt,
    Expression<int>? recentFirstAttemptLapses,
    Expression<int>? ruleVersion,
    Expression<int>? revision,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (profileId != null) 'profile_id': profileId,
      if (language != null) 'language': language,
      if (lemma != null) 'lemma': lemma,
      if (surface != null) 'surface': surface,
      if (legacyVocabId != null) 'legacy_vocab_id': legacyVocabId,
      if (lastBookId != null) 'last_book_id': lastBookId,
      if (lastBookTitle != null) 'last_book_title': lastBookTitle,
      if (userState != null) 'user_state': userState,
      if (lastAction != null) 'last_action': lastAction,
      if (stateSource != null) 'state_source': stateSource,
      if (stateUpdatedAt != null) 'state_updated_at': stateUpdatedAt,
      if (recentLookupDays != null) 'recent_lookup_days': recentLookupDays,
      if (lastLookupDay != null) 'last_lookup_day': lastLookupDay,
      if (lastReviewOutcome != null) 'last_review_outcome': lastReviewOutcome,
      if (lastReviewedAt != null) 'last_reviewed_at': lastReviewedAt,
      if (recentFirstAttemptLapses != null)
        'recent_first_attempt_lapses': recentFirstAttemptLapses,
      if (ruleVersion != null) 'rule_version': ruleVersion,
      if (revision != null) 'revision': revision,
      if (rowid != null) 'rowid': rowid,
    });
  }

  VocabProfilesCompanion copyWith({
    Value<String>? profileId,
    Value<String>? language,
    Value<String>? lemma,
    Value<String>? surface,
    Value<String?>? legacyVocabId,
    Value<String>? lastBookId,
    Value<String>? lastBookTitle,
    Value<String>? userState,
    Value<String>? lastAction,
    Value<String>? stateSource,
    Value<DateTime?>? stateUpdatedAt,
    Value<String>? recentLookupDays,
    Value<String>? lastLookupDay,
    Value<String>? lastReviewOutcome,
    Value<DateTime?>? lastReviewedAt,
    Value<int>? recentFirstAttemptLapses,
    Value<int>? ruleVersion,
    Value<int>? revision,
    Value<int>? rowid,
  }) {
    return VocabProfilesCompanion(
      profileId: profileId ?? this.profileId,
      language: language ?? this.language,
      lemma: lemma ?? this.lemma,
      surface: surface ?? this.surface,
      legacyVocabId: legacyVocabId ?? this.legacyVocabId,
      lastBookId: lastBookId ?? this.lastBookId,
      lastBookTitle: lastBookTitle ?? this.lastBookTitle,
      userState: userState ?? this.userState,
      lastAction: lastAction ?? this.lastAction,
      stateSource: stateSource ?? this.stateSource,
      stateUpdatedAt: stateUpdatedAt ?? this.stateUpdatedAt,
      recentLookupDays: recentLookupDays ?? this.recentLookupDays,
      lastLookupDay: lastLookupDay ?? this.lastLookupDay,
      lastReviewOutcome: lastReviewOutcome ?? this.lastReviewOutcome,
      lastReviewedAt: lastReviewedAt ?? this.lastReviewedAt,
      recentFirstAttemptLapses:
          recentFirstAttemptLapses ?? this.recentFirstAttemptLapses,
      ruleVersion: ruleVersion ?? this.ruleVersion,
      revision: revision ?? this.revision,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (profileId.present) {
      map['profile_id'] = Variable<String>(profileId.value);
    }
    if (language.present) {
      map['language'] = Variable<String>(language.value);
    }
    if (lemma.present) {
      map['lemma'] = Variable<String>(lemma.value);
    }
    if (surface.present) {
      map['surface'] = Variable<String>(surface.value);
    }
    if (legacyVocabId.present) {
      map['legacy_vocab_id'] = Variable<String>(legacyVocabId.value);
    }
    if (lastBookId.present) {
      map['last_book_id'] = Variable<String>(lastBookId.value);
    }
    if (lastBookTitle.present) {
      map['last_book_title'] = Variable<String>(lastBookTitle.value);
    }
    if (userState.present) {
      map['user_state'] = Variable<String>(userState.value);
    }
    if (lastAction.present) {
      map['last_action'] = Variable<String>(lastAction.value);
    }
    if (stateSource.present) {
      map['state_source'] = Variable<String>(stateSource.value);
    }
    if (stateUpdatedAt.present) {
      map['state_updated_at'] = Variable<DateTime>(stateUpdatedAt.value);
    }
    if (recentLookupDays.present) {
      map['recent_lookup_days'] = Variable<String>(recentLookupDays.value);
    }
    if (lastLookupDay.present) {
      map['last_lookup_day'] = Variable<String>(lastLookupDay.value);
    }
    if (lastReviewOutcome.present) {
      map['last_review_outcome'] = Variable<String>(lastReviewOutcome.value);
    }
    if (lastReviewedAt.present) {
      map['last_reviewed_at'] = Variable<DateTime>(lastReviewedAt.value);
    }
    if (recentFirstAttemptLapses.present) {
      map['recent_first_attempt_lapses'] = Variable<int>(
        recentFirstAttemptLapses.value,
      );
    }
    if (ruleVersion.present) {
      map['rule_version'] = Variable<int>(ruleVersion.value);
    }
    if (revision.present) {
      map['revision'] = Variable<int>(revision.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('VocabProfilesCompanion(')
          ..write('profileId: $profileId, ')
          ..write('language: $language, ')
          ..write('lemma: $lemma, ')
          ..write('surface: $surface, ')
          ..write('legacyVocabId: $legacyVocabId, ')
          ..write('lastBookId: $lastBookId, ')
          ..write('lastBookTitle: $lastBookTitle, ')
          ..write('userState: $userState, ')
          ..write('lastAction: $lastAction, ')
          ..write('stateSource: $stateSource, ')
          ..write('stateUpdatedAt: $stateUpdatedAt, ')
          ..write('recentLookupDays: $recentLookupDays, ')
          ..write('lastLookupDay: $lastLookupDay, ')
          ..write('lastReviewOutcome: $lastReviewOutcome, ')
          ..write('lastReviewedAt: $lastReviewedAt, ')
          ..write('recentFirstAttemptLapses: $recentFirstAttemptLapses, ')
          ..write('ruleVersion: $ruleVersion, ')
          ..write('revision: $revision, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ReviewStatesTable extends ReviewStates
    with TableInfo<$ReviewStatesTable, ReviewState> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ReviewStatesTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _vocabIdMeta = const VerificationMeta(
    'vocabId',
  );
  @override
  late final GeneratedColumn<String> vocabId = GeneratedColumn<String>(
    'vocab_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _easeMeta = const VerificationMeta('ease');
  @override
  late final GeneratedColumn<double> ease = GeneratedColumn<double>(
    'ease',
    aliasedName,
    false,
    type: DriftSqlType.double,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _intervalDaysMeta = const VerificationMeta(
    'intervalDays',
  );
  @override
  late final GeneratedColumn<int> intervalDays = GeneratedColumn<int>(
    'interval_days',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _repetitionsMeta = const VerificationMeta(
    'repetitions',
  );
  @override
  late final GeneratedColumn<int> repetitions = GeneratedColumn<int>(
    'repetitions',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _dueAtMeta = const VerificationMeta('dueAt');
  @override
  late final GeneratedColumn<DateTime> dueAt = GeneratedColumn<DateTime>(
    'due_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _lastReviewedAtMeta = const VerificationMeta(
    'lastReviewedAt',
  );
  @override
  late final GeneratedColumn<DateTime> lastReviewedAt =
      GeneratedColumn<DateTime>(
        'last_reviewed_at',
        aliasedName,
        true,
        type: DriftSqlType.dateTime,
        requiredDuringInsert: false,
      );
  @override
  List<GeneratedColumn> get $columns => [
    vocabId,
    ease,
    intervalDays,
    repetitions,
    dueAt,
    lastReviewedAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'review_states';
  @override
  VerificationContext validateIntegrity(
    Insertable<ReviewState> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('vocab_id')) {
      context.handle(
        _vocabIdMeta,
        vocabId.isAcceptableOrUnknown(data['vocab_id']!, _vocabIdMeta),
      );
    } else if (isInserting) {
      context.missing(_vocabIdMeta);
    }
    if (data.containsKey('ease')) {
      context.handle(
        _easeMeta,
        ease.isAcceptableOrUnknown(data['ease']!, _easeMeta),
      );
    } else if (isInserting) {
      context.missing(_easeMeta);
    }
    if (data.containsKey('interval_days')) {
      context.handle(
        _intervalDaysMeta,
        intervalDays.isAcceptableOrUnknown(
          data['interval_days']!,
          _intervalDaysMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_intervalDaysMeta);
    }
    if (data.containsKey('repetitions')) {
      context.handle(
        _repetitionsMeta,
        repetitions.isAcceptableOrUnknown(
          data['repetitions']!,
          _repetitionsMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_repetitionsMeta);
    }
    if (data.containsKey('due_at')) {
      context.handle(
        _dueAtMeta,
        dueAt.isAcceptableOrUnknown(data['due_at']!, _dueAtMeta),
      );
    } else if (isInserting) {
      context.missing(_dueAtMeta);
    }
    if (data.containsKey('last_reviewed_at')) {
      context.handle(
        _lastReviewedAtMeta,
        lastReviewedAt.isAcceptableOrUnknown(
          data['last_reviewed_at']!,
          _lastReviewedAtMeta,
        ),
      );
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {vocabId};
  @override
  ReviewState map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ReviewState(
      vocabId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}vocab_id'],
      )!,
      ease: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}ease'],
      )!,
      intervalDays: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}interval_days'],
      )!,
      repetitions: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}repetitions'],
      )!,
      dueAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}due_at'],
      )!,
      lastReviewedAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}last_reviewed_at'],
      ),
    );
  }

  @override
  $ReviewStatesTable createAlias(String alias) {
    return $ReviewStatesTable(attachedDatabase, alias);
  }
}

class ReviewState extends DataClass implements Insertable<ReviewState> {
  final String vocabId;
  final double ease;
  final int intervalDays;
  final int repetitions;
  final DateTime dueAt;
  final DateTime? lastReviewedAt;
  const ReviewState({
    required this.vocabId,
    required this.ease,
    required this.intervalDays,
    required this.repetitions,
    required this.dueAt,
    this.lastReviewedAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['vocab_id'] = Variable<String>(vocabId);
    map['ease'] = Variable<double>(ease);
    map['interval_days'] = Variable<int>(intervalDays);
    map['repetitions'] = Variable<int>(repetitions);
    map['due_at'] = Variable<DateTime>(dueAt);
    if (!nullToAbsent || lastReviewedAt != null) {
      map['last_reviewed_at'] = Variable<DateTime>(lastReviewedAt);
    }
    return map;
  }

  ReviewStatesCompanion toCompanion(bool nullToAbsent) {
    return ReviewStatesCompanion(
      vocabId: Value(vocabId),
      ease: Value(ease),
      intervalDays: Value(intervalDays),
      repetitions: Value(repetitions),
      dueAt: Value(dueAt),
      lastReviewedAt: lastReviewedAt == null && nullToAbsent
          ? const Value.absent()
          : Value(lastReviewedAt),
    );
  }

  factory ReviewState.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ReviewState(
      vocabId: serializer.fromJson<String>(json['vocabId']),
      ease: serializer.fromJson<double>(json['ease']),
      intervalDays: serializer.fromJson<int>(json['intervalDays']),
      repetitions: serializer.fromJson<int>(json['repetitions']),
      dueAt: serializer.fromJson<DateTime>(json['dueAt']),
      lastReviewedAt: serializer.fromJson<DateTime?>(json['lastReviewedAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'vocabId': serializer.toJson<String>(vocabId),
      'ease': serializer.toJson<double>(ease),
      'intervalDays': serializer.toJson<int>(intervalDays),
      'repetitions': serializer.toJson<int>(repetitions),
      'dueAt': serializer.toJson<DateTime>(dueAt),
      'lastReviewedAt': serializer.toJson<DateTime?>(lastReviewedAt),
    };
  }

  ReviewState copyWith({
    String? vocabId,
    double? ease,
    int? intervalDays,
    int? repetitions,
    DateTime? dueAt,
    Value<DateTime?> lastReviewedAt = const Value.absent(),
  }) => ReviewState(
    vocabId: vocabId ?? this.vocabId,
    ease: ease ?? this.ease,
    intervalDays: intervalDays ?? this.intervalDays,
    repetitions: repetitions ?? this.repetitions,
    dueAt: dueAt ?? this.dueAt,
    lastReviewedAt: lastReviewedAt.present
        ? lastReviewedAt.value
        : this.lastReviewedAt,
  );
  ReviewState copyWithCompanion(ReviewStatesCompanion data) {
    return ReviewState(
      vocabId: data.vocabId.present ? data.vocabId.value : this.vocabId,
      ease: data.ease.present ? data.ease.value : this.ease,
      intervalDays: data.intervalDays.present
          ? data.intervalDays.value
          : this.intervalDays,
      repetitions: data.repetitions.present
          ? data.repetitions.value
          : this.repetitions,
      dueAt: data.dueAt.present ? data.dueAt.value : this.dueAt,
      lastReviewedAt: data.lastReviewedAt.present
          ? data.lastReviewedAt.value
          : this.lastReviewedAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ReviewState(')
          ..write('vocabId: $vocabId, ')
          ..write('ease: $ease, ')
          ..write('intervalDays: $intervalDays, ')
          ..write('repetitions: $repetitions, ')
          ..write('dueAt: $dueAt, ')
          ..write('lastReviewedAt: $lastReviewedAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    vocabId,
    ease,
    intervalDays,
    repetitions,
    dueAt,
    lastReviewedAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ReviewState &&
          other.vocabId == this.vocabId &&
          other.ease == this.ease &&
          other.intervalDays == this.intervalDays &&
          other.repetitions == this.repetitions &&
          other.dueAt == this.dueAt &&
          other.lastReviewedAt == this.lastReviewedAt);
}

class ReviewStatesCompanion extends UpdateCompanion<ReviewState> {
  final Value<String> vocabId;
  final Value<double> ease;
  final Value<int> intervalDays;
  final Value<int> repetitions;
  final Value<DateTime> dueAt;
  final Value<DateTime?> lastReviewedAt;
  final Value<int> rowid;
  const ReviewStatesCompanion({
    this.vocabId = const Value.absent(),
    this.ease = const Value.absent(),
    this.intervalDays = const Value.absent(),
    this.repetitions = const Value.absent(),
    this.dueAt = const Value.absent(),
    this.lastReviewedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ReviewStatesCompanion.insert({
    required String vocabId,
    required double ease,
    required int intervalDays,
    required int repetitions,
    required DateTime dueAt,
    this.lastReviewedAt = const Value.absent(),
    this.rowid = const Value.absent(),
  }) : vocabId = Value(vocabId),
       ease = Value(ease),
       intervalDays = Value(intervalDays),
       repetitions = Value(repetitions),
       dueAt = Value(dueAt);
  static Insertable<ReviewState> custom({
    Expression<String>? vocabId,
    Expression<double>? ease,
    Expression<int>? intervalDays,
    Expression<int>? repetitions,
    Expression<DateTime>? dueAt,
    Expression<DateTime>? lastReviewedAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (vocabId != null) 'vocab_id': vocabId,
      if (ease != null) 'ease': ease,
      if (intervalDays != null) 'interval_days': intervalDays,
      if (repetitions != null) 'repetitions': repetitions,
      if (dueAt != null) 'due_at': dueAt,
      if (lastReviewedAt != null) 'last_reviewed_at': lastReviewedAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ReviewStatesCompanion copyWith({
    Value<String>? vocabId,
    Value<double>? ease,
    Value<int>? intervalDays,
    Value<int>? repetitions,
    Value<DateTime>? dueAt,
    Value<DateTime?>? lastReviewedAt,
    Value<int>? rowid,
  }) {
    return ReviewStatesCompanion(
      vocabId: vocabId ?? this.vocabId,
      ease: ease ?? this.ease,
      intervalDays: intervalDays ?? this.intervalDays,
      repetitions: repetitions ?? this.repetitions,
      dueAt: dueAt ?? this.dueAt,
      lastReviewedAt: lastReviewedAt ?? this.lastReviewedAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (vocabId.present) {
      map['vocab_id'] = Variable<String>(vocabId.value);
    }
    if (ease.present) {
      map['ease'] = Variable<double>(ease.value);
    }
    if (intervalDays.present) {
      map['interval_days'] = Variable<int>(intervalDays.value);
    }
    if (repetitions.present) {
      map['repetitions'] = Variable<int>(repetitions.value);
    }
    if (dueAt.present) {
      map['due_at'] = Variable<DateTime>(dueAt.value);
    }
    if (lastReviewedAt.present) {
      map['last_reviewed_at'] = Variable<DateTime>(lastReviewedAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ReviewStatesCompanion(')
          ..write('vocabId: $vocabId, ')
          ..write('ease: $ease, ')
          ..write('intervalDays: $intervalDays, ')
          ..write('repetitions: $repetitions, ')
          ..write('dueAt: $dueAt, ')
          ..write('lastReviewedAt: $lastReviewedAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $AiCacheTable extends AiCache with TableInfo<$AiCacheTable, AiCacheData> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $AiCacheTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _keyMeta = const VerificationMeta('key');
  @override
  late final GeneratedColumn<String> key = GeneratedColumn<String>(
    'key',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _valueMeta = const VerificationMeta('value');
  @override
  late final GeneratedColumn<String> value = GeneratedColumn<String>(
    'value',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [key, value, createdAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'ai_cache';
  @override
  VerificationContext validateIntegrity(
    Insertable<AiCacheData> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('key')) {
      context.handle(
        _keyMeta,
        key.isAcceptableOrUnknown(data['key']!, _keyMeta),
      );
    } else if (isInserting) {
      context.missing(_keyMeta);
    }
    if (data.containsKey('value')) {
      context.handle(
        _valueMeta,
        value.isAcceptableOrUnknown(data['value']!, _valueMeta),
      );
    } else if (isInserting) {
      context.missing(_valueMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {key};
  @override
  AiCacheData map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return AiCacheData(
      key: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}key'],
      )!,
      value: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}value'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $AiCacheTable createAlias(String alias) {
    return $AiCacheTable(attachedDatabase, alias);
  }
}

class AiCacheData extends DataClass implements Insertable<AiCacheData> {
  final String key;
  final String value;
  final DateTime createdAt;
  const AiCacheData({
    required this.key,
    required this.value,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['key'] = Variable<String>(key);
    map['value'] = Variable<String>(value);
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  AiCacheCompanion toCompanion(bool nullToAbsent) {
    return AiCacheCompanion(
      key: Value(key),
      value: Value(value),
      createdAt: Value(createdAt),
    );
  }

  factory AiCacheData.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return AiCacheData(
      key: serializer.fromJson<String>(json['key']),
      value: serializer.fromJson<String>(json['value']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'key': serializer.toJson<String>(key),
      'value': serializer.toJson<String>(value),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  AiCacheData copyWith({String? key, String? value, DateTime? createdAt}) =>
      AiCacheData(
        key: key ?? this.key,
        value: value ?? this.value,
        createdAt: createdAt ?? this.createdAt,
      );
  AiCacheData copyWithCompanion(AiCacheCompanion data) {
    return AiCacheData(
      key: data.key.present ? data.key.value : this.key,
      value: data.value.present ? data.value.value : this.value,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('AiCacheData(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(key, value, createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is AiCacheData &&
          other.key == this.key &&
          other.value == this.value &&
          other.createdAt == this.createdAt);
}

class AiCacheCompanion extends UpdateCompanion<AiCacheData> {
  final Value<String> key;
  final Value<String> value;
  final Value<DateTime> createdAt;
  final Value<int> rowid;
  const AiCacheCompanion({
    this.key = const Value.absent(),
    this.value = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  AiCacheCompanion.insert({
    required String key,
    required String value,
    required DateTime createdAt,
    this.rowid = const Value.absent(),
  }) : key = Value(key),
       value = Value(value),
       createdAt = Value(createdAt);
  static Insertable<AiCacheData> custom({
    Expression<String>? key,
    Expression<String>? value,
    Expression<DateTime>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (key != null) 'key': key,
      if (value != null) 'value': value,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  AiCacheCompanion copyWith({
    Value<String>? key,
    Value<String>? value,
    Value<DateTime>? createdAt,
    Value<int>? rowid,
  }) {
    return AiCacheCompanion(
      key: key ?? this.key,
      value: value ?? this.value,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (key.present) {
      map['key'] = Variable<String>(key.value);
    }
    if (value.present) {
      map['value'] = Variable<String>(value.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('AiCacheCompanion(')
          ..write('key: $key, ')
          ..write('value: $value, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $HighlightsTable extends Highlights
    with TableInfo<$HighlightsTable, Highlight> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $HighlightsTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bookIdMeta = const VerificationMeta('bookId');
  @override
  late final GeneratedColumn<String> bookId = GeneratedColumn<String>(
    'book_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _paragraphIdMeta = const VerificationMeta(
    'paragraphId',
  );
  @override
  late final GeneratedColumn<String> paragraphId = GeneratedColumn<String>(
    'paragraph_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [id, bookId, paragraphId, createdAt];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'highlights';
  @override
  VerificationContext validateIntegrity(
    Insertable<Highlight> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('book_id')) {
      context.handle(
        _bookIdMeta,
        bookId.isAcceptableOrUnknown(data['book_id']!, _bookIdMeta),
      );
    } else if (isInserting) {
      context.missing(_bookIdMeta);
    }
    if (data.containsKey('paragraph_id')) {
      context.handle(
        _paragraphIdMeta,
        paragraphId.isAcceptableOrUnknown(
          data['paragraph_id']!,
          _paragraphIdMeta,
        ),
      );
    } else if (isInserting) {
      context.missing(_paragraphIdMeta);
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  Highlight map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return Highlight(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      bookId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}book_id'],
      )!,
      paragraphId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}paragraph_id'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $HighlightsTable createAlias(String alias) {
    return $HighlightsTable(attachedDatabase, alias);
  }
}

class Highlight extends DataClass implements Insertable<Highlight> {
  final String id;
  final String bookId;
  final String paragraphId;
  final DateTime createdAt;
  const Highlight({
    required this.id,
    required this.bookId,
    required this.paragraphId,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['book_id'] = Variable<String>(bookId);
    map['paragraph_id'] = Variable<String>(paragraphId);
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  HighlightsCompanion toCompanion(bool nullToAbsent) {
    return HighlightsCompanion(
      id: Value(id),
      bookId: Value(bookId),
      paragraphId: Value(paragraphId),
      createdAt: Value(createdAt),
    );
  }

  factory Highlight.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return Highlight(
      id: serializer.fromJson<String>(json['id']),
      bookId: serializer.fromJson<String>(json['bookId']),
      paragraphId: serializer.fromJson<String>(json['paragraphId']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'bookId': serializer.toJson<String>(bookId),
      'paragraphId': serializer.toJson<String>(paragraphId),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  Highlight copyWith({
    String? id,
    String? bookId,
    String? paragraphId,
    DateTime? createdAt,
  }) => Highlight(
    id: id ?? this.id,
    bookId: bookId ?? this.bookId,
    paragraphId: paragraphId ?? this.paragraphId,
    createdAt: createdAt ?? this.createdAt,
  );
  Highlight copyWithCompanion(HighlightsCompanion data) {
    return Highlight(
      id: data.id.present ? data.id.value : this.id,
      bookId: data.bookId.present ? data.bookId.value : this.bookId,
      paragraphId: data.paragraphId.present
          ? data.paragraphId.value
          : this.paragraphId,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('Highlight(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('paragraphId: $paragraphId, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(id, bookId, paragraphId, createdAt);
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is Highlight &&
          other.id == this.id &&
          other.bookId == this.bookId &&
          other.paragraphId == this.paragraphId &&
          other.createdAt == this.createdAt);
}

class HighlightsCompanion extends UpdateCompanion<Highlight> {
  final Value<String> id;
  final Value<String> bookId;
  final Value<String> paragraphId;
  final Value<DateTime> createdAt;
  final Value<int> rowid;
  const HighlightsCompanion({
    this.id = const Value.absent(),
    this.bookId = const Value.absent(),
    this.paragraphId = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  HighlightsCompanion.insert({
    required String id,
    required String bookId,
    required String paragraphId,
    required DateTime createdAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       bookId = Value(bookId),
       paragraphId = Value(paragraphId),
       createdAt = Value(createdAt);
  static Insertable<Highlight> custom({
    Expression<String>? id,
    Expression<String>? bookId,
    Expression<String>? paragraphId,
    Expression<DateTime>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (bookId != null) 'book_id': bookId,
      if (paragraphId != null) 'paragraph_id': paragraphId,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  HighlightsCompanion copyWith({
    Value<String>? id,
    Value<String>? bookId,
    Value<String>? paragraphId,
    Value<DateTime>? createdAt,
    Value<int>? rowid,
  }) {
    return HighlightsCompanion(
      id: id ?? this.id,
      bookId: bookId ?? this.bookId,
      paragraphId: paragraphId ?? this.paragraphId,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (bookId.present) {
      map['book_id'] = Variable<String>(bookId.value);
    }
    if (paragraphId.present) {
      map['paragraph_id'] = Variable<String>(paragraphId.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('HighlightsCompanion(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('paragraphId: $paragraphId, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

class $ReadingBookmarksTable extends ReadingBookmarks
    with TableInfo<$ReadingBookmarksTable, ReadingBookmark> {
  @override
  final GeneratedDatabase attachedDatabase;
  final String? _alias;
  $ReadingBookmarksTable(this.attachedDatabase, [this._alias]);
  static const VerificationMeta _idMeta = const VerificationMeta('id');
  @override
  late final GeneratedColumn<String> id = GeneratedColumn<String>(
    'id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _bookIdMeta = const VerificationMeta('bookId');
  @override
  late final GeneratedColumn<String> bookId = GeneratedColumn<String>(
    'book_id',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: true,
  );
  static const VerificationMeta _paragraphIdMeta = const VerificationMeta(
    'paragraphId',
  );
  @override
  late final GeneratedColumn<String> paragraphId = GeneratedColumn<String>(
    'paragraph_id',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _textOffsetMeta = const VerificationMeta(
    'textOffset',
  );
  @override
  late final GeneratedColumn<int> textOffset = GeneratedColumn<int>(
    'text_offset',
    aliasedName,
    false,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
    defaultValue: const Constant(0),
  );
  static const VerificationMeta _pdfPageMeta = const VerificationMeta(
    'pdfPage',
  );
  @override
  late final GeneratedColumn<int> pdfPage = GeneratedColumn<int>(
    'pdf_page',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _pdfFractionMeta = const VerificationMeta(
    'pdfFraction',
  );
  @override
  late final GeneratedColumn<double> pdfFraction = GeneratedColumn<double>(
    'pdf_fraction',
    aliasedName,
    true,
    type: DriftSqlType.double,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _legacyUnitMeta = const VerificationMeta(
    'legacyUnit',
  );
  @override
  late final GeneratedColumn<String> legacyUnit = GeneratedColumn<String>(
    'legacy_unit',
    aliasedName,
    true,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _legacyIndexMeta = const VerificationMeta(
    'legacyIndex',
  );
  @override
  late final GeneratedColumn<int> legacyIndex = GeneratedColumn<int>(
    'legacy_index',
    aliasedName,
    true,
    type: DriftSqlType.int,
    requiredDuringInsert: false,
  );
  static const VerificationMeta _excerptMeta = const VerificationMeta(
    'excerpt',
  );
  @override
  late final GeneratedColumn<String> excerpt = GeneratedColumn<String>(
    'excerpt',
    aliasedName,
    false,
    type: DriftSqlType.string,
    requiredDuringInsert: false,
    defaultValue: const Constant(''),
  );
  static const VerificationMeta _createdAtMeta = const VerificationMeta(
    'createdAt',
  );
  @override
  late final GeneratedColumn<DateTime> createdAt = GeneratedColumn<DateTime>(
    'created_at',
    aliasedName,
    false,
    type: DriftSqlType.dateTime,
    requiredDuringInsert: true,
  );
  @override
  List<GeneratedColumn> get $columns => [
    id,
    bookId,
    paragraphId,
    textOffset,
    pdfPage,
    pdfFraction,
    legacyUnit,
    legacyIndex,
    excerpt,
    createdAt,
  ];
  @override
  String get aliasedName => _alias ?? actualTableName;
  @override
  String get actualTableName => $name;
  static const String $name = 'reading_bookmarks';
  @override
  VerificationContext validateIntegrity(
    Insertable<ReadingBookmark> instance, {
    bool isInserting = false,
  }) {
    final context = VerificationContext();
    final data = instance.toColumns(true);
    if (data.containsKey('id')) {
      context.handle(_idMeta, id.isAcceptableOrUnknown(data['id']!, _idMeta));
    } else if (isInserting) {
      context.missing(_idMeta);
    }
    if (data.containsKey('book_id')) {
      context.handle(
        _bookIdMeta,
        bookId.isAcceptableOrUnknown(data['book_id']!, _bookIdMeta),
      );
    } else if (isInserting) {
      context.missing(_bookIdMeta);
    }
    if (data.containsKey('paragraph_id')) {
      context.handle(
        _paragraphIdMeta,
        paragraphId.isAcceptableOrUnknown(
          data['paragraph_id']!,
          _paragraphIdMeta,
        ),
      );
    }
    if (data.containsKey('text_offset')) {
      context.handle(
        _textOffsetMeta,
        textOffset.isAcceptableOrUnknown(data['text_offset']!, _textOffsetMeta),
      );
    }
    if (data.containsKey('pdf_page')) {
      context.handle(
        _pdfPageMeta,
        pdfPage.isAcceptableOrUnknown(data['pdf_page']!, _pdfPageMeta),
      );
    }
    if (data.containsKey('pdf_fraction')) {
      context.handle(
        _pdfFractionMeta,
        pdfFraction.isAcceptableOrUnknown(
          data['pdf_fraction']!,
          _pdfFractionMeta,
        ),
      );
    }
    if (data.containsKey('legacy_unit')) {
      context.handle(
        _legacyUnitMeta,
        legacyUnit.isAcceptableOrUnknown(data['legacy_unit']!, _legacyUnitMeta),
      );
    }
    if (data.containsKey('legacy_index')) {
      context.handle(
        _legacyIndexMeta,
        legacyIndex.isAcceptableOrUnknown(
          data['legacy_index']!,
          _legacyIndexMeta,
        ),
      );
    }
    if (data.containsKey('excerpt')) {
      context.handle(
        _excerptMeta,
        excerpt.isAcceptableOrUnknown(data['excerpt']!, _excerptMeta),
      );
    }
    if (data.containsKey('created_at')) {
      context.handle(
        _createdAtMeta,
        createdAt.isAcceptableOrUnknown(data['created_at']!, _createdAtMeta),
      );
    } else if (isInserting) {
      context.missing(_createdAtMeta);
    }
    return context;
  }

  @override
  Set<GeneratedColumn> get $primaryKey => {id};
  @override
  ReadingBookmark map(Map<String, dynamic> data, {String? tablePrefix}) {
    final effectivePrefix = tablePrefix != null ? '$tablePrefix.' : '';
    return ReadingBookmark(
      id: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}id'],
      )!,
      bookId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}book_id'],
      )!,
      paragraphId: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}paragraph_id'],
      ),
      textOffset: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}text_offset'],
      )!,
      pdfPage: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}pdf_page'],
      ),
      pdfFraction: attachedDatabase.typeMapping.read(
        DriftSqlType.double,
        data['${effectivePrefix}pdf_fraction'],
      ),
      legacyUnit: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}legacy_unit'],
      ),
      legacyIndex: attachedDatabase.typeMapping.read(
        DriftSqlType.int,
        data['${effectivePrefix}legacy_index'],
      ),
      excerpt: attachedDatabase.typeMapping.read(
        DriftSqlType.string,
        data['${effectivePrefix}excerpt'],
      )!,
      createdAt: attachedDatabase.typeMapping.read(
        DriftSqlType.dateTime,
        data['${effectivePrefix}created_at'],
      )!,
    );
  }

  @override
  $ReadingBookmarksTable createAlias(String alias) {
    return $ReadingBookmarksTable(attachedDatabase, alias);
  }
}

class ReadingBookmark extends DataClass implements Insertable<ReadingBookmark> {
  final String id;
  final String bookId;
  final String? paragraphId;
  final int textOffset;
  final int? pdfPage;
  final double? pdfFraction;
  final String? legacyUnit;
  final int? legacyIndex;
  final String excerpt;
  final DateTime createdAt;
  const ReadingBookmark({
    required this.id,
    required this.bookId,
    this.paragraphId,
    required this.textOffset,
    this.pdfPage,
    this.pdfFraction,
    this.legacyUnit,
    this.legacyIndex,
    required this.excerpt,
    required this.createdAt,
  });
  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    map['id'] = Variable<String>(id);
    map['book_id'] = Variable<String>(bookId);
    if (!nullToAbsent || paragraphId != null) {
      map['paragraph_id'] = Variable<String>(paragraphId);
    }
    map['text_offset'] = Variable<int>(textOffset);
    if (!nullToAbsent || pdfPage != null) {
      map['pdf_page'] = Variable<int>(pdfPage);
    }
    if (!nullToAbsent || pdfFraction != null) {
      map['pdf_fraction'] = Variable<double>(pdfFraction);
    }
    if (!nullToAbsent || legacyUnit != null) {
      map['legacy_unit'] = Variable<String>(legacyUnit);
    }
    if (!nullToAbsent || legacyIndex != null) {
      map['legacy_index'] = Variable<int>(legacyIndex);
    }
    map['excerpt'] = Variable<String>(excerpt);
    map['created_at'] = Variable<DateTime>(createdAt);
    return map;
  }

  ReadingBookmarksCompanion toCompanion(bool nullToAbsent) {
    return ReadingBookmarksCompanion(
      id: Value(id),
      bookId: Value(bookId),
      paragraphId: paragraphId == null && nullToAbsent
          ? const Value.absent()
          : Value(paragraphId),
      textOffset: Value(textOffset),
      pdfPage: pdfPage == null && nullToAbsent
          ? const Value.absent()
          : Value(pdfPage),
      pdfFraction: pdfFraction == null && nullToAbsent
          ? const Value.absent()
          : Value(pdfFraction),
      legacyUnit: legacyUnit == null && nullToAbsent
          ? const Value.absent()
          : Value(legacyUnit),
      legacyIndex: legacyIndex == null && nullToAbsent
          ? const Value.absent()
          : Value(legacyIndex),
      excerpt: Value(excerpt),
      createdAt: Value(createdAt),
    );
  }

  factory ReadingBookmark.fromJson(
    Map<String, dynamic> json, {
    ValueSerializer? serializer,
  }) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return ReadingBookmark(
      id: serializer.fromJson<String>(json['id']),
      bookId: serializer.fromJson<String>(json['bookId']),
      paragraphId: serializer.fromJson<String?>(json['paragraphId']),
      textOffset: serializer.fromJson<int>(json['textOffset']),
      pdfPage: serializer.fromJson<int?>(json['pdfPage']),
      pdfFraction: serializer.fromJson<double?>(json['pdfFraction']),
      legacyUnit: serializer.fromJson<String?>(json['legacyUnit']),
      legacyIndex: serializer.fromJson<int?>(json['legacyIndex']),
      excerpt: serializer.fromJson<String>(json['excerpt']),
      createdAt: serializer.fromJson<DateTime>(json['createdAt']),
    );
  }
  @override
  Map<String, dynamic> toJson({ValueSerializer? serializer}) {
    serializer ??= driftRuntimeOptions.defaultSerializer;
    return <String, dynamic>{
      'id': serializer.toJson<String>(id),
      'bookId': serializer.toJson<String>(bookId),
      'paragraphId': serializer.toJson<String?>(paragraphId),
      'textOffset': serializer.toJson<int>(textOffset),
      'pdfPage': serializer.toJson<int?>(pdfPage),
      'pdfFraction': serializer.toJson<double?>(pdfFraction),
      'legacyUnit': serializer.toJson<String?>(legacyUnit),
      'legacyIndex': serializer.toJson<int?>(legacyIndex),
      'excerpt': serializer.toJson<String>(excerpt),
      'createdAt': serializer.toJson<DateTime>(createdAt),
    };
  }

  ReadingBookmark copyWith({
    String? id,
    String? bookId,
    Value<String?> paragraphId = const Value.absent(),
    int? textOffset,
    Value<int?> pdfPage = const Value.absent(),
    Value<double?> pdfFraction = const Value.absent(),
    Value<String?> legacyUnit = const Value.absent(),
    Value<int?> legacyIndex = const Value.absent(),
    String? excerpt,
    DateTime? createdAt,
  }) => ReadingBookmark(
    id: id ?? this.id,
    bookId: bookId ?? this.bookId,
    paragraphId: paragraphId.present ? paragraphId.value : this.paragraphId,
    textOffset: textOffset ?? this.textOffset,
    pdfPage: pdfPage.present ? pdfPage.value : this.pdfPage,
    pdfFraction: pdfFraction.present ? pdfFraction.value : this.pdfFraction,
    legacyUnit: legacyUnit.present ? legacyUnit.value : this.legacyUnit,
    legacyIndex: legacyIndex.present ? legacyIndex.value : this.legacyIndex,
    excerpt: excerpt ?? this.excerpt,
    createdAt: createdAt ?? this.createdAt,
  );
  ReadingBookmark copyWithCompanion(ReadingBookmarksCompanion data) {
    return ReadingBookmark(
      id: data.id.present ? data.id.value : this.id,
      bookId: data.bookId.present ? data.bookId.value : this.bookId,
      paragraphId: data.paragraphId.present
          ? data.paragraphId.value
          : this.paragraphId,
      textOffset: data.textOffset.present
          ? data.textOffset.value
          : this.textOffset,
      pdfPage: data.pdfPage.present ? data.pdfPage.value : this.pdfPage,
      pdfFraction: data.pdfFraction.present
          ? data.pdfFraction.value
          : this.pdfFraction,
      legacyUnit: data.legacyUnit.present
          ? data.legacyUnit.value
          : this.legacyUnit,
      legacyIndex: data.legacyIndex.present
          ? data.legacyIndex.value
          : this.legacyIndex,
      excerpt: data.excerpt.present ? data.excerpt.value : this.excerpt,
      createdAt: data.createdAt.present ? data.createdAt.value : this.createdAt,
    );
  }

  @override
  String toString() {
    return (StringBuffer('ReadingBookmark(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('paragraphId: $paragraphId, ')
          ..write('textOffset: $textOffset, ')
          ..write('pdfPage: $pdfPage, ')
          ..write('pdfFraction: $pdfFraction, ')
          ..write('legacyUnit: $legacyUnit, ')
          ..write('legacyIndex: $legacyIndex, ')
          ..write('excerpt: $excerpt, ')
          ..write('createdAt: $createdAt')
          ..write(')'))
        .toString();
  }

  @override
  int get hashCode => Object.hash(
    id,
    bookId,
    paragraphId,
    textOffset,
    pdfPage,
    pdfFraction,
    legacyUnit,
    legacyIndex,
    excerpt,
    createdAt,
  );
  @override
  bool operator ==(Object other) =>
      identical(this, other) ||
      (other is ReadingBookmark &&
          other.id == this.id &&
          other.bookId == this.bookId &&
          other.paragraphId == this.paragraphId &&
          other.textOffset == this.textOffset &&
          other.pdfPage == this.pdfPage &&
          other.pdfFraction == this.pdfFraction &&
          other.legacyUnit == this.legacyUnit &&
          other.legacyIndex == this.legacyIndex &&
          other.excerpt == this.excerpt &&
          other.createdAt == this.createdAt);
}

class ReadingBookmarksCompanion extends UpdateCompanion<ReadingBookmark> {
  final Value<String> id;
  final Value<String> bookId;
  final Value<String?> paragraphId;
  final Value<int> textOffset;
  final Value<int?> pdfPage;
  final Value<double?> pdfFraction;
  final Value<String?> legacyUnit;
  final Value<int?> legacyIndex;
  final Value<String> excerpt;
  final Value<DateTime> createdAt;
  final Value<int> rowid;
  const ReadingBookmarksCompanion({
    this.id = const Value.absent(),
    this.bookId = const Value.absent(),
    this.paragraphId = const Value.absent(),
    this.textOffset = const Value.absent(),
    this.pdfPage = const Value.absent(),
    this.pdfFraction = const Value.absent(),
    this.legacyUnit = const Value.absent(),
    this.legacyIndex = const Value.absent(),
    this.excerpt = const Value.absent(),
    this.createdAt = const Value.absent(),
    this.rowid = const Value.absent(),
  });
  ReadingBookmarksCompanion.insert({
    required String id,
    required String bookId,
    this.paragraphId = const Value.absent(),
    this.textOffset = const Value.absent(),
    this.pdfPage = const Value.absent(),
    this.pdfFraction = const Value.absent(),
    this.legacyUnit = const Value.absent(),
    this.legacyIndex = const Value.absent(),
    this.excerpt = const Value.absent(),
    required DateTime createdAt,
    this.rowid = const Value.absent(),
  }) : id = Value(id),
       bookId = Value(bookId),
       createdAt = Value(createdAt);
  static Insertable<ReadingBookmark> custom({
    Expression<String>? id,
    Expression<String>? bookId,
    Expression<String>? paragraphId,
    Expression<int>? textOffset,
    Expression<int>? pdfPage,
    Expression<double>? pdfFraction,
    Expression<String>? legacyUnit,
    Expression<int>? legacyIndex,
    Expression<String>? excerpt,
    Expression<DateTime>? createdAt,
    Expression<int>? rowid,
  }) {
    return RawValuesInsertable({
      if (id != null) 'id': id,
      if (bookId != null) 'book_id': bookId,
      if (paragraphId != null) 'paragraph_id': paragraphId,
      if (textOffset != null) 'text_offset': textOffset,
      if (pdfPage != null) 'pdf_page': pdfPage,
      if (pdfFraction != null) 'pdf_fraction': pdfFraction,
      if (legacyUnit != null) 'legacy_unit': legacyUnit,
      if (legacyIndex != null) 'legacy_index': legacyIndex,
      if (excerpt != null) 'excerpt': excerpt,
      if (createdAt != null) 'created_at': createdAt,
      if (rowid != null) 'rowid': rowid,
    });
  }

  ReadingBookmarksCompanion copyWith({
    Value<String>? id,
    Value<String>? bookId,
    Value<String?>? paragraphId,
    Value<int>? textOffset,
    Value<int?>? pdfPage,
    Value<double?>? pdfFraction,
    Value<String?>? legacyUnit,
    Value<int?>? legacyIndex,
    Value<String>? excerpt,
    Value<DateTime>? createdAt,
    Value<int>? rowid,
  }) {
    return ReadingBookmarksCompanion(
      id: id ?? this.id,
      bookId: bookId ?? this.bookId,
      paragraphId: paragraphId ?? this.paragraphId,
      textOffset: textOffset ?? this.textOffset,
      pdfPage: pdfPage ?? this.pdfPage,
      pdfFraction: pdfFraction ?? this.pdfFraction,
      legacyUnit: legacyUnit ?? this.legacyUnit,
      legacyIndex: legacyIndex ?? this.legacyIndex,
      excerpt: excerpt ?? this.excerpt,
      createdAt: createdAt ?? this.createdAt,
      rowid: rowid ?? this.rowid,
    );
  }

  @override
  Map<String, Expression> toColumns(bool nullToAbsent) {
    final map = <String, Expression>{};
    if (id.present) {
      map['id'] = Variable<String>(id.value);
    }
    if (bookId.present) {
      map['book_id'] = Variable<String>(bookId.value);
    }
    if (paragraphId.present) {
      map['paragraph_id'] = Variable<String>(paragraphId.value);
    }
    if (textOffset.present) {
      map['text_offset'] = Variable<int>(textOffset.value);
    }
    if (pdfPage.present) {
      map['pdf_page'] = Variable<int>(pdfPage.value);
    }
    if (pdfFraction.present) {
      map['pdf_fraction'] = Variable<double>(pdfFraction.value);
    }
    if (legacyUnit.present) {
      map['legacy_unit'] = Variable<String>(legacyUnit.value);
    }
    if (legacyIndex.present) {
      map['legacy_index'] = Variable<int>(legacyIndex.value);
    }
    if (excerpt.present) {
      map['excerpt'] = Variable<String>(excerpt.value);
    }
    if (createdAt.present) {
      map['created_at'] = Variable<DateTime>(createdAt.value);
    }
    if (rowid.present) {
      map['rowid'] = Variable<int>(rowid.value);
    }
    return map;
  }

  @override
  String toString() {
    return (StringBuffer('ReadingBookmarksCompanion(')
          ..write('id: $id, ')
          ..write('bookId: $bookId, ')
          ..write('paragraphId: $paragraphId, ')
          ..write('textOffset: $textOffset, ')
          ..write('pdfPage: $pdfPage, ')
          ..write('pdfFraction: $pdfFraction, ')
          ..write('legacyUnit: $legacyUnit, ')
          ..write('legacyIndex: $legacyIndex, ')
          ..write('excerpt: $excerpt, ')
          ..write('createdAt: $createdAt, ')
          ..write('rowid: $rowid')
          ..write(')'))
        .toString();
  }
}

abstract class _$AppDatabase extends GeneratedDatabase {
  _$AppDatabase(QueryExecutor e) : super(e);
  $AppDatabaseManager get managers => $AppDatabaseManager(this);
  late final $BooksTable books = $BooksTable(this);
  late final $ChaptersTable chapters = $ChaptersTable(this);
  late final $ParagraphsTable paragraphs = $ParagraphsTable(this);
  late final $KnownWordsTable knownWords = $KnownWordsTable(this);
  late final $VocabEntriesTable vocabEntries = $VocabEntriesTable(this);
  late final $VocabContextsTable vocabContexts = $VocabContextsTable(this);
  late final $VocabProfilesTable vocabProfiles = $VocabProfilesTable(this);
  late final $ReviewStatesTable reviewStates = $ReviewStatesTable(this);
  late final $AiCacheTable aiCache = $AiCacheTable(this);
  late final $HighlightsTable highlights = $HighlightsTable(this);
  late final $ReadingBookmarksTable readingBookmarks = $ReadingBookmarksTable(
    this,
  );
  late final BooksDao booksDao = BooksDao(this as AppDatabase);
  late final ReaderDao readerDao = ReaderDao(this as AppDatabase);
  late final VocabDao vocabDao = VocabDao(this as AppDatabase);
  @override
  Iterable<TableInfo<Table, Object?>> get allTables =>
      allSchemaEntities.whereType<TableInfo<Table, Object?>>();
  @override
  List<DatabaseSchemaEntity> get allSchemaEntities => [
    books,
    chapters,
    paragraphs,
    knownWords,
    vocabEntries,
    vocabContexts,
    vocabProfiles,
    reviewStates,
    aiCache,
    highlights,
    readingBookmarks,
  ];
}

typedef $$BooksTableCreateCompanionBuilder =
    BooksCompanion Function({
      required String id,
      required String title,
      required String author,
      required String sourceType,
      required String filePath,
      Value<String?> coverPath,
      required DateTime addedAt,
      Value<DateTime?> lastOpenedAt,
      Value<String?> progressParagraphId,
      Value<double> progressPercent,
      Value<int?> progressOffset,
      Value<int?> progressPdfPage,
      Value<double?> progressPdfFraction,
      Value<bool?> horizontalPaging,
      Value<String?> contentHash,
      Value<String?> readingMode,
      Value<bool?> showInlineZh,
      Value<int> rowid,
    });
typedef $$BooksTableUpdateCompanionBuilder =
    BooksCompanion Function({
      Value<String> id,
      Value<String> title,
      Value<String> author,
      Value<String> sourceType,
      Value<String> filePath,
      Value<String?> coverPath,
      Value<DateTime> addedAt,
      Value<DateTime?> lastOpenedAt,
      Value<String?> progressParagraphId,
      Value<double> progressPercent,
      Value<int?> progressOffset,
      Value<int?> progressPdfPage,
      Value<double?> progressPdfFraction,
      Value<bool?> horizontalPaging,
      Value<String?> contentHash,
      Value<String?> readingMode,
      Value<bool?> showInlineZh,
      Value<int> rowid,
    });

class $$BooksTableFilterComposer extends Composer<_$AppDatabase, $BooksTable> {
  $$BooksTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get author => $composableBuilder(
    column: $table.author,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sourceType => $composableBuilder(
    column: $table.sourceType,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get filePath => $composableBuilder(
    column: $table.filePath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get coverPath => $composableBuilder(
    column: $table.coverPath,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get addedAt => $composableBuilder(
    column: $table.addedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get lastOpenedAt => $composableBuilder(
    column: $table.lastOpenedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get progressParagraphId => $composableBuilder(
    column: $table.progressParagraphId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get progressPercent => $composableBuilder(
    column: $table.progressPercent,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get progressOffset => $composableBuilder(
    column: $table.progressOffset,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get progressPdfPage => $composableBuilder(
    column: $table.progressPdfPage,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get progressPdfFraction => $composableBuilder(
    column: $table.progressPdfFraction,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get horizontalPaging => $composableBuilder(
    column: $table.horizontalPaging,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get contentHash => $composableBuilder(
    column: $table.contentHash,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get readingMode => $composableBuilder(
    column: $table.readingMode,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get showInlineZh => $composableBuilder(
    column: $table.showInlineZh,
    builder: (column) => ColumnFilters(column),
  );
}

class $$BooksTableOrderingComposer
    extends Composer<_$AppDatabase, $BooksTable> {
  $$BooksTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get author => $composableBuilder(
    column: $table.author,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sourceType => $composableBuilder(
    column: $table.sourceType,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get filePath => $composableBuilder(
    column: $table.filePath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get coverPath => $composableBuilder(
    column: $table.coverPath,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get addedAt => $composableBuilder(
    column: $table.addedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get lastOpenedAt => $composableBuilder(
    column: $table.lastOpenedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get progressParagraphId => $composableBuilder(
    column: $table.progressParagraphId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get progressPercent => $composableBuilder(
    column: $table.progressPercent,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get progressOffset => $composableBuilder(
    column: $table.progressOffset,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get progressPdfPage => $composableBuilder(
    column: $table.progressPdfPage,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get progressPdfFraction => $composableBuilder(
    column: $table.progressPdfFraction,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get horizontalPaging => $composableBuilder(
    column: $table.horizontalPaging,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get contentHash => $composableBuilder(
    column: $table.contentHash,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get readingMode => $composableBuilder(
    column: $table.readingMode,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get showInlineZh => $composableBuilder(
    column: $table.showInlineZh,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$BooksTableAnnotationComposer
    extends Composer<_$AppDatabase, $BooksTable> {
  $$BooksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);

  GeneratedColumn<String> get author =>
      $composableBuilder(column: $table.author, builder: (column) => column);

  GeneratedColumn<String> get sourceType => $composableBuilder(
    column: $table.sourceType,
    builder: (column) => column,
  );

  GeneratedColumn<String> get filePath =>
      $composableBuilder(column: $table.filePath, builder: (column) => column);

  GeneratedColumn<String> get coverPath =>
      $composableBuilder(column: $table.coverPath, builder: (column) => column);

  GeneratedColumn<DateTime> get addedAt =>
      $composableBuilder(column: $table.addedAt, builder: (column) => column);

  GeneratedColumn<DateTime> get lastOpenedAt => $composableBuilder(
    column: $table.lastOpenedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get progressParagraphId => $composableBuilder(
    column: $table.progressParagraphId,
    builder: (column) => column,
  );

  GeneratedColumn<double> get progressPercent => $composableBuilder(
    column: $table.progressPercent,
    builder: (column) => column,
  );

  GeneratedColumn<int> get progressOffset => $composableBuilder(
    column: $table.progressOffset,
    builder: (column) => column,
  );

  GeneratedColumn<int> get progressPdfPage => $composableBuilder(
    column: $table.progressPdfPage,
    builder: (column) => column,
  );

  GeneratedColumn<double> get progressPdfFraction => $composableBuilder(
    column: $table.progressPdfFraction,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get horizontalPaging => $composableBuilder(
    column: $table.horizontalPaging,
    builder: (column) => column,
  );

  GeneratedColumn<String> get contentHash => $composableBuilder(
    column: $table.contentHash,
    builder: (column) => column,
  );

  GeneratedColumn<String> get readingMode => $composableBuilder(
    column: $table.readingMode,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get showInlineZh => $composableBuilder(
    column: $table.showInlineZh,
    builder: (column) => column,
  );
}

class $$BooksTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $BooksTable,
          Book,
          $$BooksTableFilterComposer,
          $$BooksTableOrderingComposer,
          $$BooksTableAnnotationComposer,
          $$BooksTableCreateCompanionBuilder,
          $$BooksTableUpdateCompanionBuilder,
          (Book, BaseReferences<_$AppDatabase, $BooksTable, Book>),
          Book,
          PrefetchHooks Function()
        > {
  $$BooksTableTableManager(_$AppDatabase db, $BooksTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$BooksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$BooksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$BooksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<String> author = const Value.absent(),
                Value<String> sourceType = const Value.absent(),
                Value<String> filePath = const Value.absent(),
                Value<String?> coverPath = const Value.absent(),
                Value<DateTime> addedAt = const Value.absent(),
                Value<DateTime?> lastOpenedAt = const Value.absent(),
                Value<String?> progressParagraphId = const Value.absent(),
                Value<double> progressPercent = const Value.absent(),
                Value<int?> progressOffset = const Value.absent(),
                Value<int?> progressPdfPage = const Value.absent(),
                Value<double?> progressPdfFraction = const Value.absent(),
                Value<bool?> horizontalPaging = const Value.absent(),
                Value<String?> contentHash = const Value.absent(),
                Value<String?> readingMode = const Value.absent(),
                Value<bool?> showInlineZh = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => BooksCompanion(
                id: id,
                title: title,
                author: author,
                sourceType: sourceType,
                filePath: filePath,
                coverPath: coverPath,
                addedAt: addedAt,
                lastOpenedAt: lastOpenedAt,
                progressParagraphId: progressParagraphId,
                progressPercent: progressPercent,
                progressOffset: progressOffset,
                progressPdfPage: progressPdfPage,
                progressPdfFraction: progressPdfFraction,
                horizontalPaging: horizontalPaging,
                contentHash: contentHash,
                readingMode: readingMode,
                showInlineZh: showInlineZh,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String title,
                required String author,
                required String sourceType,
                required String filePath,
                Value<String?> coverPath = const Value.absent(),
                required DateTime addedAt,
                Value<DateTime?> lastOpenedAt = const Value.absent(),
                Value<String?> progressParagraphId = const Value.absent(),
                Value<double> progressPercent = const Value.absent(),
                Value<int?> progressOffset = const Value.absent(),
                Value<int?> progressPdfPage = const Value.absent(),
                Value<double?> progressPdfFraction = const Value.absent(),
                Value<bool?> horizontalPaging = const Value.absent(),
                Value<String?> contentHash = const Value.absent(),
                Value<String?> readingMode = const Value.absent(),
                Value<bool?> showInlineZh = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => BooksCompanion.insert(
                id: id,
                title: title,
                author: author,
                sourceType: sourceType,
                filePath: filePath,
                coverPath: coverPath,
                addedAt: addedAt,
                lastOpenedAt: lastOpenedAt,
                progressParagraphId: progressParagraphId,
                progressPercent: progressPercent,
                progressOffset: progressOffset,
                progressPdfPage: progressPdfPage,
                progressPdfFraction: progressPdfFraction,
                horizontalPaging: horizontalPaging,
                contentHash: contentHash,
                readingMode: readingMode,
                showInlineZh: showInlineZh,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$BooksTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $BooksTable,
      Book,
      $$BooksTableFilterComposer,
      $$BooksTableOrderingComposer,
      $$BooksTableAnnotationComposer,
      $$BooksTableCreateCompanionBuilder,
      $$BooksTableUpdateCompanionBuilder,
      (Book, BaseReferences<_$AppDatabase, $BooksTable, Book>),
      Book,
      PrefetchHooks Function()
    >;
typedef $$ChaptersTableCreateCompanionBuilder =
    ChaptersCompanion Function({
      required String id,
      required String bookId,
      required int index,
      required String title,
      Value<int> rowid,
    });
typedef $$ChaptersTableUpdateCompanionBuilder =
    ChaptersCompanion Function({
      Value<String> id,
      Value<String> bookId,
      Value<int> index,
      Value<String> title,
      Value<int> rowid,
    });

class $$ChaptersTableFilterComposer
    extends Composer<_$AppDatabase, $ChaptersTable> {
  $$ChaptersTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get bookId => $composableBuilder(
    column: $table.bookId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get index => $composableBuilder(
    column: $table.index,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ChaptersTableOrderingComposer
    extends Composer<_$AppDatabase, $ChaptersTable> {
  $$ChaptersTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get bookId => $composableBuilder(
    column: $table.bookId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get index => $composableBuilder(
    column: $table.index,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get title => $composableBuilder(
    column: $table.title,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ChaptersTableAnnotationComposer
    extends Composer<_$AppDatabase, $ChaptersTable> {
  $$ChaptersTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get bookId =>
      $composableBuilder(column: $table.bookId, builder: (column) => column);

  GeneratedColumn<int> get index =>
      $composableBuilder(column: $table.index, builder: (column) => column);

  GeneratedColumn<String> get title =>
      $composableBuilder(column: $table.title, builder: (column) => column);
}

class $$ChaptersTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ChaptersTable,
          Chapter,
          $$ChaptersTableFilterComposer,
          $$ChaptersTableOrderingComposer,
          $$ChaptersTableAnnotationComposer,
          $$ChaptersTableCreateCompanionBuilder,
          $$ChaptersTableUpdateCompanionBuilder,
          (Chapter, BaseReferences<_$AppDatabase, $ChaptersTable, Chapter>),
          Chapter,
          PrefetchHooks Function()
        > {
  $$ChaptersTableTableManager(_$AppDatabase db, $ChaptersTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ChaptersTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ChaptersTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ChaptersTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> bookId = const Value.absent(),
                Value<int> index = const Value.absent(),
                Value<String> title = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ChaptersCompanion(
                id: id,
                bookId: bookId,
                index: index,
                title: title,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String bookId,
                required int index,
                required String title,
                Value<int> rowid = const Value.absent(),
              }) => ChaptersCompanion.insert(
                id: id,
                bookId: bookId,
                index: index,
                title: title,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ChaptersTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ChaptersTable,
      Chapter,
      $$ChaptersTableFilterComposer,
      $$ChaptersTableOrderingComposer,
      $$ChaptersTableAnnotationComposer,
      $$ChaptersTableCreateCompanionBuilder,
      $$ChaptersTableUpdateCompanionBuilder,
      (Chapter, BaseReferences<_$AppDatabase, $ChaptersTable, Chapter>),
      Chapter,
      PrefetchHooks Function()
    >;
typedef $$ParagraphsTableCreateCompanionBuilder =
    ParagraphsCompanion Function({
      required String id,
      required String bookId,
      required String chapterId,
      required int index,
      required String content,
      Value<int?> sourcePdfPage,
      Value<int> rowid,
    });
typedef $$ParagraphsTableUpdateCompanionBuilder =
    ParagraphsCompanion Function({
      Value<String> id,
      Value<String> bookId,
      Value<String> chapterId,
      Value<int> index,
      Value<String> content,
      Value<int?> sourcePdfPage,
      Value<int> rowid,
    });

class $$ParagraphsTableFilterComposer
    extends Composer<_$AppDatabase, $ParagraphsTable> {
  $$ParagraphsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get bookId => $composableBuilder(
    column: $table.bookId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get chapterId => $composableBuilder(
    column: $table.chapterId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get index => $composableBuilder(
    column: $table.index,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get content => $composableBuilder(
    column: $table.content,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get sourcePdfPage => $composableBuilder(
    column: $table.sourcePdfPage,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ParagraphsTableOrderingComposer
    extends Composer<_$AppDatabase, $ParagraphsTable> {
  $$ParagraphsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get bookId => $composableBuilder(
    column: $table.bookId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get chapterId => $composableBuilder(
    column: $table.chapterId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get index => $composableBuilder(
    column: $table.index,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get content => $composableBuilder(
    column: $table.content,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get sourcePdfPage => $composableBuilder(
    column: $table.sourcePdfPage,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ParagraphsTableAnnotationComposer
    extends Composer<_$AppDatabase, $ParagraphsTable> {
  $$ParagraphsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get bookId =>
      $composableBuilder(column: $table.bookId, builder: (column) => column);

  GeneratedColumn<String> get chapterId =>
      $composableBuilder(column: $table.chapterId, builder: (column) => column);

  GeneratedColumn<int> get index =>
      $composableBuilder(column: $table.index, builder: (column) => column);

  GeneratedColumn<String> get content =>
      $composableBuilder(column: $table.content, builder: (column) => column);

  GeneratedColumn<int> get sourcePdfPage => $composableBuilder(
    column: $table.sourcePdfPage,
    builder: (column) => column,
  );
}

class $$ParagraphsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ParagraphsTable,
          Paragraph,
          $$ParagraphsTableFilterComposer,
          $$ParagraphsTableOrderingComposer,
          $$ParagraphsTableAnnotationComposer,
          $$ParagraphsTableCreateCompanionBuilder,
          $$ParagraphsTableUpdateCompanionBuilder,
          (
            Paragraph,
            BaseReferences<_$AppDatabase, $ParagraphsTable, Paragraph>,
          ),
          Paragraph,
          PrefetchHooks Function()
        > {
  $$ParagraphsTableTableManager(_$AppDatabase db, $ParagraphsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ParagraphsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ParagraphsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ParagraphsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> bookId = const Value.absent(),
                Value<String> chapterId = const Value.absent(),
                Value<int> index = const Value.absent(),
                Value<String> content = const Value.absent(),
                Value<int?> sourcePdfPage = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ParagraphsCompanion(
                id: id,
                bookId: bookId,
                chapterId: chapterId,
                index: index,
                content: content,
                sourcePdfPage: sourcePdfPage,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String bookId,
                required String chapterId,
                required int index,
                required String content,
                Value<int?> sourcePdfPage = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ParagraphsCompanion.insert(
                id: id,
                bookId: bookId,
                chapterId: chapterId,
                index: index,
                content: content,
                sourcePdfPage: sourcePdfPage,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ParagraphsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ParagraphsTable,
      Paragraph,
      $$ParagraphsTableFilterComposer,
      $$ParagraphsTableOrderingComposer,
      $$ParagraphsTableAnnotationComposer,
      $$ParagraphsTableCreateCompanionBuilder,
      $$ParagraphsTableUpdateCompanionBuilder,
      (Paragraph, BaseReferences<_$AppDatabase, $ParagraphsTable, Paragraph>),
      Paragraph,
      PrefetchHooks Function()
    >;
typedef $$KnownWordsTableCreateCompanionBuilder =
    KnownWordsCompanion Function({
      required String lemma,
      required DateTime markedAt,
      Value<int> rowid,
    });
typedef $$KnownWordsTableUpdateCompanionBuilder =
    KnownWordsCompanion Function({
      Value<String> lemma,
      Value<DateTime> markedAt,
      Value<int> rowid,
    });

class $$KnownWordsTableFilterComposer
    extends Composer<_$AppDatabase, $KnownWordsTable> {
  $$KnownWordsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get lemma => $composableBuilder(
    column: $table.lemma,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get markedAt => $composableBuilder(
    column: $table.markedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$KnownWordsTableOrderingComposer
    extends Composer<_$AppDatabase, $KnownWordsTable> {
  $$KnownWordsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get lemma => $composableBuilder(
    column: $table.lemma,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get markedAt => $composableBuilder(
    column: $table.markedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$KnownWordsTableAnnotationComposer
    extends Composer<_$AppDatabase, $KnownWordsTable> {
  $$KnownWordsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get lemma =>
      $composableBuilder(column: $table.lemma, builder: (column) => column);

  GeneratedColumn<DateTime> get markedAt =>
      $composableBuilder(column: $table.markedAt, builder: (column) => column);
}

class $$KnownWordsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $KnownWordsTable,
          KnownWord,
          $$KnownWordsTableFilterComposer,
          $$KnownWordsTableOrderingComposer,
          $$KnownWordsTableAnnotationComposer,
          $$KnownWordsTableCreateCompanionBuilder,
          $$KnownWordsTableUpdateCompanionBuilder,
          (
            KnownWord,
            BaseReferences<_$AppDatabase, $KnownWordsTable, KnownWord>,
          ),
          KnownWord,
          PrefetchHooks Function()
        > {
  $$KnownWordsTableTableManager(_$AppDatabase db, $KnownWordsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$KnownWordsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$KnownWordsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$KnownWordsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> lemma = const Value.absent(),
                Value<DateTime> markedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => KnownWordsCompanion(
                lemma: lemma,
                markedAt: markedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String lemma,
                required DateTime markedAt,
                Value<int> rowid = const Value.absent(),
              }) => KnownWordsCompanion.insert(
                lemma: lemma,
                markedAt: markedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$KnownWordsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $KnownWordsTable,
      KnownWord,
      $$KnownWordsTableFilterComposer,
      $$KnownWordsTableOrderingComposer,
      $$KnownWordsTableAnnotationComposer,
      $$KnownWordsTableCreateCompanionBuilder,
      $$KnownWordsTableUpdateCompanionBuilder,
      (KnownWord, BaseReferences<_$AppDatabase, $KnownWordsTable, KnownWord>),
      KnownWord,
      PrefetchHooks Function()
    >;
typedef $$VocabEntriesTableCreateCompanionBuilder =
    VocabEntriesCompanion Function({
      required String id,
      required String lemma,
      required String surface,
      required String sentence,
      required String bookId,
      required String paragraphId,
      required String dictSense,
      required String contextSense,
      Value<String> senseSource,
      required DateTime createdAt,
      Value<String> status,
      Value<DateTime?> masteredAt,
      Value<int> rowid,
    });
typedef $$VocabEntriesTableUpdateCompanionBuilder =
    VocabEntriesCompanion Function({
      Value<String> id,
      Value<String> lemma,
      Value<String> surface,
      Value<String> sentence,
      Value<String> bookId,
      Value<String> paragraphId,
      Value<String> dictSense,
      Value<String> contextSense,
      Value<String> senseSource,
      Value<DateTime> createdAt,
      Value<String> status,
      Value<DateTime?> masteredAt,
      Value<int> rowid,
    });

class $$VocabEntriesTableFilterComposer
    extends Composer<_$AppDatabase, $VocabEntriesTable> {
  $$VocabEntriesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lemma => $composableBuilder(
    column: $table.lemma,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get surface => $composableBuilder(
    column: $table.surface,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sentence => $composableBuilder(
    column: $table.sentence,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get bookId => $composableBuilder(
    column: $table.bookId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get paragraphId => $composableBuilder(
    column: $table.paragraphId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get dictSense => $composableBuilder(
    column: $table.dictSense,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get contextSense => $composableBuilder(
    column: $table.contextSense,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get senseSource => $composableBuilder(
    column: $table.senseSource,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get masteredAt => $composableBuilder(
    column: $table.masteredAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$VocabEntriesTableOrderingComposer
    extends Composer<_$AppDatabase, $VocabEntriesTable> {
  $$VocabEntriesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lemma => $composableBuilder(
    column: $table.lemma,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get surface => $composableBuilder(
    column: $table.surface,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sentence => $composableBuilder(
    column: $table.sentence,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get bookId => $composableBuilder(
    column: $table.bookId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get paragraphId => $composableBuilder(
    column: $table.paragraphId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get dictSense => $composableBuilder(
    column: $table.dictSense,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get contextSense => $composableBuilder(
    column: $table.contextSense,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get senseSource => $composableBuilder(
    column: $table.senseSource,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get status => $composableBuilder(
    column: $table.status,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get masteredAt => $composableBuilder(
    column: $table.masteredAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$VocabEntriesTableAnnotationComposer
    extends Composer<_$AppDatabase, $VocabEntriesTable> {
  $$VocabEntriesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get lemma =>
      $composableBuilder(column: $table.lemma, builder: (column) => column);

  GeneratedColumn<String> get surface =>
      $composableBuilder(column: $table.surface, builder: (column) => column);

  GeneratedColumn<String> get sentence =>
      $composableBuilder(column: $table.sentence, builder: (column) => column);

  GeneratedColumn<String> get bookId =>
      $composableBuilder(column: $table.bookId, builder: (column) => column);

  GeneratedColumn<String> get paragraphId => $composableBuilder(
    column: $table.paragraphId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get dictSense =>
      $composableBuilder(column: $table.dictSense, builder: (column) => column);

  GeneratedColumn<String> get contextSense => $composableBuilder(
    column: $table.contextSense,
    builder: (column) => column,
  );

  GeneratedColumn<String> get senseSource => $composableBuilder(
    column: $table.senseSource,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);

  GeneratedColumn<String> get status =>
      $composableBuilder(column: $table.status, builder: (column) => column);

  GeneratedColumn<DateTime> get masteredAt => $composableBuilder(
    column: $table.masteredAt,
    builder: (column) => column,
  );
}

class $$VocabEntriesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $VocabEntriesTable,
          VocabEntry,
          $$VocabEntriesTableFilterComposer,
          $$VocabEntriesTableOrderingComposer,
          $$VocabEntriesTableAnnotationComposer,
          $$VocabEntriesTableCreateCompanionBuilder,
          $$VocabEntriesTableUpdateCompanionBuilder,
          (
            VocabEntry,
            BaseReferences<_$AppDatabase, $VocabEntriesTable, VocabEntry>,
          ),
          VocabEntry,
          PrefetchHooks Function()
        > {
  $$VocabEntriesTableTableManager(_$AppDatabase db, $VocabEntriesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$VocabEntriesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$VocabEntriesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$VocabEntriesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> lemma = const Value.absent(),
                Value<String> surface = const Value.absent(),
                Value<String> sentence = const Value.absent(),
                Value<String> bookId = const Value.absent(),
                Value<String> paragraphId = const Value.absent(),
                Value<String> dictSense = const Value.absent(),
                Value<String> contextSense = const Value.absent(),
                Value<String> senseSource = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<String> status = const Value.absent(),
                Value<DateTime?> masteredAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => VocabEntriesCompanion(
                id: id,
                lemma: lemma,
                surface: surface,
                sentence: sentence,
                bookId: bookId,
                paragraphId: paragraphId,
                dictSense: dictSense,
                contextSense: contextSense,
                senseSource: senseSource,
                createdAt: createdAt,
                status: status,
                masteredAt: masteredAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String lemma,
                required String surface,
                required String sentence,
                required String bookId,
                required String paragraphId,
                required String dictSense,
                required String contextSense,
                Value<String> senseSource = const Value.absent(),
                required DateTime createdAt,
                Value<String> status = const Value.absent(),
                Value<DateTime?> masteredAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => VocabEntriesCompanion.insert(
                id: id,
                lemma: lemma,
                surface: surface,
                sentence: sentence,
                bookId: bookId,
                paragraphId: paragraphId,
                dictSense: dictSense,
                contextSense: contextSense,
                senseSource: senseSource,
                createdAt: createdAt,
                status: status,
                masteredAt: masteredAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$VocabEntriesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $VocabEntriesTable,
      VocabEntry,
      $$VocabEntriesTableFilterComposer,
      $$VocabEntriesTableOrderingComposer,
      $$VocabEntriesTableAnnotationComposer,
      $$VocabEntriesTableCreateCompanionBuilder,
      $$VocabEntriesTableUpdateCompanionBuilder,
      (
        VocabEntry,
        BaseReferences<_$AppDatabase, $VocabEntriesTable, VocabEntry>,
      ),
      VocabEntry,
      PrefetchHooks Function()
    >;
typedef $$VocabContextsTableCreateCompanionBuilder =
    VocabContextsCompanion Function({
      required String id,
      required String vocabId,
      required String surface,
      required String sentence,
      required String bookId,
      Value<String> bookTitleSnapshot,
      required String paragraphId,
      required String contextSense,
      Value<String> senseSource,
      Value<bool> isPrimary,
      required DateTime createdAt,
      Value<int> rowid,
    });
typedef $$VocabContextsTableUpdateCompanionBuilder =
    VocabContextsCompanion Function({
      Value<String> id,
      Value<String> vocabId,
      Value<String> surface,
      Value<String> sentence,
      Value<String> bookId,
      Value<String> bookTitleSnapshot,
      Value<String> paragraphId,
      Value<String> contextSense,
      Value<String> senseSource,
      Value<bool> isPrimary,
      Value<DateTime> createdAt,
      Value<int> rowid,
    });

class $$VocabContextsTableFilterComposer
    extends Composer<_$AppDatabase, $VocabContextsTable> {
  $$VocabContextsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get vocabId => $composableBuilder(
    column: $table.vocabId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get surface => $composableBuilder(
    column: $table.surface,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get sentence => $composableBuilder(
    column: $table.sentence,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get bookId => $composableBuilder(
    column: $table.bookId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get bookTitleSnapshot => $composableBuilder(
    column: $table.bookTitleSnapshot,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get paragraphId => $composableBuilder(
    column: $table.paragraphId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get contextSense => $composableBuilder(
    column: $table.contextSense,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get senseSource => $composableBuilder(
    column: $table.senseSource,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<bool> get isPrimary => $composableBuilder(
    column: $table.isPrimary,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$VocabContextsTableOrderingComposer
    extends Composer<_$AppDatabase, $VocabContextsTable> {
  $$VocabContextsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get vocabId => $composableBuilder(
    column: $table.vocabId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get surface => $composableBuilder(
    column: $table.surface,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get sentence => $composableBuilder(
    column: $table.sentence,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get bookId => $composableBuilder(
    column: $table.bookId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get bookTitleSnapshot => $composableBuilder(
    column: $table.bookTitleSnapshot,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get paragraphId => $composableBuilder(
    column: $table.paragraphId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get contextSense => $composableBuilder(
    column: $table.contextSense,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get senseSource => $composableBuilder(
    column: $table.senseSource,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<bool> get isPrimary => $composableBuilder(
    column: $table.isPrimary,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$VocabContextsTableAnnotationComposer
    extends Composer<_$AppDatabase, $VocabContextsTable> {
  $$VocabContextsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get vocabId =>
      $composableBuilder(column: $table.vocabId, builder: (column) => column);

  GeneratedColumn<String> get surface =>
      $composableBuilder(column: $table.surface, builder: (column) => column);

  GeneratedColumn<String> get sentence =>
      $composableBuilder(column: $table.sentence, builder: (column) => column);

  GeneratedColumn<String> get bookId =>
      $composableBuilder(column: $table.bookId, builder: (column) => column);

  GeneratedColumn<String> get bookTitleSnapshot => $composableBuilder(
    column: $table.bookTitleSnapshot,
    builder: (column) => column,
  );

  GeneratedColumn<String> get paragraphId => $composableBuilder(
    column: $table.paragraphId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get contextSense => $composableBuilder(
    column: $table.contextSense,
    builder: (column) => column,
  );

  GeneratedColumn<String> get senseSource => $composableBuilder(
    column: $table.senseSource,
    builder: (column) => column,
  );

  GeneratedColumn<bool> get isPrimary =>
      $composableBuilder(column: $table.isPrimary, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$VocabContextsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $VocabContextsTable,
          VocabContext,
          $$VocabContextsTableFilterComposer,
          $$VocabContextsTableOrderingComposer,
          $$VocabContextsTableAnnotationComposer,
          $$VocabContextsTableCreateCompanionBuilder,
          $$VocabContextsTableUpdateCompanionBuilder,
          (
            VocabContext,
            BaseReferences<_$AppDatabase, $VocabContextsTable, VocabContext>,
          ),
          VocabContext,
          PrefetchHooks Function()
        > {
  $$VocabContextsTableTableManager(_$AppDatabase db, $VocabContextsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$VocabContextsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$VocabContextsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$VocabContextsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> vocabId = const Value.absent(),
                Value<String> surface = const Value.absent(),
                Value<String> sentence = const Value.absent(),
                Value<String> bookId = const Value.absent(),
                Value<String> bookTitleSnapshot = const Value.absent(),
                Value<String> paragraphId = const Value.absent(),
                Value<String> contextSense = const Value.absent(),
                Value<String> senseSource = const Value.absent(),
                Value<bool> isPrimary = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => VocabContextsCompanion(
                id: id,
                vocabId: vocabId,
                surface: surface,
                sentence: sentence,
                bookId: bookId,
                bookTitleSnapshot: bookTitleSnapshot,
                paragraphId: paragraphId,
                contextSense: contextSense,
                senseSource: senseSource,
                isPrimary: isPrimary,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String vocabId,
                required String surface,
                required String sentence,
                required String bookId,
                Value<String> bookTitleSnapshot = const Value.absent(),
                required String paragraphId,
                required String contextSense,
                Value<String> senseSource = const Value.absent(),
                Value<bool> isPrimary = const Value.absent(),
                required DateTime createdAt,
                Value<int> rowid = const Value.absent(),
              }) => VocabContextsCompanion.insert(
                id: id,
                vocabId: vocabId,
                surface: surface,
                sentence: sentence,
                bookId: bookId,
                bookTitleSnapshot: bookTitleSnapshot,
                paragraphId: paragraphId,
                contextSense: contextSense,
                senseSource: senseSource,
                isPrimary: isPrimary,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$VocabContextsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $VocabContextsTable,
      VocabContext,
      $$VocabContextsTableFilterComposer,
      $$VocabContextsTableOrderingComposer,
      $$VocabContextsTableAnnotationComposer,
      $$VocabContextsTableCreateCompanionBuilder,
      $$VocabContextsTableUpdateCompanionBuilder,
      (
        VocabContext,
        BaseReferences<_$AppDatabase, $VocabContextsTable, VocabContext>,
      ),
      VocabContext,
      PrefetchHooks Function()
    >;
typedef $$VocabProfilesTableCreateCompanionBuilder =
    VocabProfilesCompanion Function({
      Value<String> profileId,
      Value<String> language,
      required String lemma,
      Value<String> surface,
      Value<String?> legacyVocabId,
      Value<String> lastBookId,
      Value<String> lastBookTitle,
      Value<String> userState,
      Value<String> lastAction,
      Value<String> stateSource,
      Value<DateTime?> stateUpdatedAt,
      Value<String> recentLookupDays,
      Value<String> lastLookupDay,
      Value<String> lastReviewOutcome,
      Value<DateTime?> lastReviewedAt,
      Value<int> recentFirstAttemptLapses,
      Value<int> ruleVersion,
      Value<int> revision,
      Value<int> rowid,
    });
typedef $$VocabProfilesTableUpdateCompanionBuilder =
    VocabProfilesCompanion Function({
      Value<String> profileId,
      Value<String> language,
      Value<String> lemma,
      Value<String> surface,
      Value<String?> legacyVocabId,
      Value<String> lastBookId,
      Value<String> lastBookTitle,
      Value<String> userState,
      Value<String> lastAction,
      Value<String> stateSource,
      Value<DateTime?> stateUpdatedAt,
      Value<String> recentLookupDays,
      Value<String> lastLookupDay,
      Value<String> lastReviewOutcome,
      Value<DateTime?> lastReviewedAt,
      Value<int> recentFirstAttemptLapses,
      Value<int> ruleVersion,
      Value<int> revision,
      Value<int> rowid,
    });

class $$VocabProfilesTableFilterComposer
    extends Composer<_$AppDatabase, $VocabProfilesTable> {
  $$VocabProfilesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get profileId => $composableBuilder(
    column: $table.profileId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get language => $composableBuilder(
    column: $table.language,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lemma => $composableBuilder(
    column: $table.lemma,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get surface => $composableBuilder(
    column: $table.surface,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get legacyVocabId => $composableBuilder(
    column: $table.legacyVocabId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastBookId => $composableBuilder(
    column: $table.lastBookId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastBookTitle => $composableBuilder(
    column: $table.lastBookTitle,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get userState => $composableBuilder(
    column: $table.userState,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastAction => $composableBuilder(
    column: $table.lastAction,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get stateSource => $composableBuilder(
    column: $table.stateSource,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get stateUpdatedAt => $composableBuilder(
    column: $table.stateUpdatedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get recentLookupDays => $composableBuilder(
    column: $table.recentLookupDays,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastLookupDay => $composableBuilder(
    column: $table.lastLookupDay,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get lastReviewOutcome => $composableBuilder(
    column: $table.lastReviewOutcome,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get lastReviewedAt => $composableBuilder(
    column: $table.lastReviewedAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get recentFirstAttemptLapses => $composableBuilder(
    column: $table.recentFirstAttemptLapses,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get ruleVersion => $composableBuilder(
    column: $table.ruleVersion,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnFilters(column),
  );
}

class $$VocabProfilesTableOrderingComposer
    extends Composer<_$AppDatabase, $VocabProfilesTable> {
  $$VocabProfilesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get profileId => $composableBuilder(
    column: $table.profileId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get language => $composableBuilder(
    column: $table.language,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lemma => $composableBuilder(
    column: $table.lemma,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get surface => $composableBuilder(
    column: $table.surface,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get legacyVocabId => $composableBuilder(
    column: $table.legacyVocabId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastBookId => $composableBuilder(
    column: $table.lastBookId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastBookTitle => $composableBuilder(
    column: $table.lastBookTitle,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get userState => $composableBuilder(
    column: $table.userState,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastAction => $composableBuilder(
    column: $table.lastAction,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get stateSource => $composableBuilder(
    column: $table.stateSource,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get stateUpdatedAt => $composableBuilder(
    column: $table.stateUpdatedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get recentLookupDays => $composableBuilder(
    column: $table.recentLookupDays,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastLookupDay => $composableBuilder(
    column: $table.lastLookupDay,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get lastReviewOutcome => $composableBuilder(
    column: $table.lastReviewOutcome,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get lastReviewedAt => $composableBuilder(
    column: $table.lastReviewedAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get recentFirstAttemptLapses => $composableBuilder(
    column: $table.recentFirstAttemptLapses,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get ruleVersion => $composableBuilder(
    column: $table.ruleVersion,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get revision => $composableBuilder(
    column: $table.revision,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$VocabProfilesTableAnnotationComposer
    extends Composer<_$AppDatabase, $VocabProfilesTable> {
  $$VocabProfilesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get profileId =>
      $composableBuilder(column: $table.profileId, builder: (column) => column);

  GeneratedColumn<String> get language =>
      $composableBuilder(column: $table.language, builder: (column) => column);

  GeneratedColumn<String> get lemma =>
      $composableBuilder(column: $table.lemma, builder: (column) => column);

  GeneratedColumn<String> get surface =>
      $composableBuilder(column: $table.surface, builder: (column) => column);

  GeneratedColumn<String> get legacyVocabId => $composableBuilder(
    column: $table.legacyVocabId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastBookId => $composableBuilder(
    column: $table.lastBookId,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastBookTitle => $composableBuilder(
    column: $table.lastBookTitle,
    builder: (column) => column,
  );

  GeneratedColumn<String> get userState =>
      $composableBuilder(column: $table.userState, builder: (column) => column);

  GeneratedColumn<String> get lastAction => $composableBuilder(
    column: $table.lastAction,
    builder: (column) => column,
  );

  GeneratedColumn<String> get stateSource => $composableBuilder(
    column: $table.stateSource,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get stateUpdatedAt => $composableBuilder(
    column: $table.stateUpdatedAt,
    builder: (column) => column,
  );

  GeneratedColumn<String> get recentLookupDays => $composableBuilder(
    column: $table.recentLookupDays,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastLookupDay => $composableBuilder(
    column: $table.lastLookupDay,
    builder: (column) => column,
  );

  GeneratedColumn<String> get lastReviewOutcome => $composableBuilder(
    column: $table.lastReviewOutcome,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get lastReviewedAt => $composableBuilder(
    column: $table.lastReviewedAt,
    builder: (column) => column,
  );

  GeneratedColumn<int> get recentFirstAttemptLapses => $composableBuilder(
    column: $table.recentFirstAttemptLapses,
    builder: (column) => column,
  );

  GeneratedColumn<int> get ruleVersion => $composableBuilder(
    column: $table.ruleVersion,
    builder: (column) => column,
  );

  GeneratedColumn<int> get revision =>
      $composableBuilder(column: $table.revision, builder: (column) => column);
}

class $$VocabProfilesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $VocabProfilesTable,
          VocabProfile,
          $$VocabProfilesTableFilterComposer,
          $$VocabProfilesTableOrderingComposer,
          $$VocabProfilesTableAnnotationComposer,
          $$VocabProfilesTableCreateCompanionBuilder,
          $$VocabProfilesTableUpdateCompanionBuilder,
          (
            VocabProfile,
            BaseReferences<_$AppDatabase, $VocabProfilesTable, VocabProfile>,
          ),
          VocabProfile,
          PrefetchHooks Function()
        > {
  $$VocabProfilesTableTableManager(_$AppDatabase db, $VocabProfilesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$VocabProfilesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$VocabProfilesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$VocabProfilesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> profileId = const Value.absent(),
                Value<String> language = const Value.absent(),
                Value<String> lemma = const Value.absent(),
                Value<String> surface = const Value.absent(),
                Value<String?> legacyVocabId = const Value.absent(),
                Value<String> lastBookId = const Value.absent(),
                Value<String> lastBookTitle = const Value.absent(),
                Value<String> userState = const Value.absent(),
                Value<String> lastAction = const Value.absent(),
                Value<String> stateSource = const Value.absent(),
                Value<DateTime?> stateUpdatedAt = const Value.absent(),
                Value<String> recentLookupDays = const Value.absent(),
                Value<String> lastLookupDay = const Value.absent(),
                Value<String> lastReviewOutcome = const Value.absent(),
                Value<DateTime?> lastReviewedAt = const Value.absent(),
                Value<int> recentFirstAttemptLapses = const Value.absent(),
                Value<int> ruleVersion = const Value.absent(),
                Value<int> revision = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => VocabProfilesCompanion(
                profileId: profileId,
                language: language,
                lemma: lemma,
                surface: surface,
                legacyVocabId: legacyVocabId,
                lastBookId: lastBookId,
                lastBookTitle: lastBookTitle,
                userState: userState,
                lastAction: lastAction,
                stateSource: stateSource,
                stateUpdatedAt: stateUpdatedAt,
                recentLookupDays: recentLookupDays,
                lastLookupDay: lastLookupDay,
                lastReviewOutcome: lastReviewOutcome,
                lastReviewedAt: lastReviewedAt,
                recentFirstAttemptLapses: recentFirstAttemptLapses,
                ruleVersion: ruleVersion,
                revision: revision,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                Value<String> profileId = const Value.absent(),
                Value<String> language = const Value.absent(),
                required String lemma,
                Value<String> surface = const Value.absent(),
                Value<String?> legacyVocabId = const Value.absent(),
                Value<String> lastBookId = const Value.absent(),
                Value<String> lastBookTitle = const Value.absent(),
                Value<String> userState = const Value.absent(),
                Value<String> lastAction = const Value.absent(),
                Value<String> stateSource = const Value.absent(),
                Value<DateTime?> stateUpdatedAt = const Value.absent(),
                Value<String> recentLookupDays = const Value.absent(),
                Value<String> lastLookupDay = const Value.absent(),
                Value<String> lastReviewOutcome = const Value.absent(),
                Value<DateTime?> lastReviewedAt = const Value.absent(),
                Value<int> recentFirstAttemptLapses = const Value.absent(),
                Value<int> ruleVersion = const Value.absent(),
                Value<int> revision = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => VocabProfilesCompanion.insert(
                profileId: profileId,
                language: language,
                lemma: lemma,
                surface: surface,
                legacyVocabId: legacyVocabId,
                lastBookId: lastBookId,
                lastBookTitle: lastBookTitle,
                userState: userState,
                lastAction: lastAction,
                stateSource: stateSource,
                stateUpdatedAt: stateUpdatedAt,
                recentLookupDays: recentLookupDays,
                lastLookupDay: lastLookupDay,
                lastReviewOutcome: lastReviewOutcome,
                lastReviewedAt: lastReviewedAt,
                recentFirstAttemptLapses: recentFirstAttemptLapses,
                ruleVersion: ruleVersion,
                revision: revision,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$VocabProfilesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $VocabProfilesTable,
      VocabProfile,
      $$VocabProfilesTableFilterComposer,
      $$VocabProfilesTableOrderingComposer,
      $$VocabProfilesTableAnnotationComposer,
      $$VocabProfilesTableCreateCompanionBuilder,
      $$VocabProfilesTableUpdateCompanionBuilder,
      (
        VocabProfile,
        BaseReferences<_$AppDatabase, $VocabProfilesTable, VocabProfile>,
      ),
      VocabProfile,
      PrefetchHooks Function()
    >;
typedef $$ReviewStatesTableCreateCompanionBuilder =
    ReviewStatesCompanion Function({
      required String vocabId,
      required double ease,
      required int intervalDays,
      required int repetitions,
      required DateTime dueAt,
      Value<DateTime?> lastReviewedAt,
      Value<int> rowid,
    });
typedef $$ReviewStatesTableUpdateCompanionBuilder =
    ReviewStatesCompanion Function({
      Value<String> vocabId,
      Value<double> ease,
      Value<int> intervalDays,
      Value<int> repetitions,
      Value<DateTime> dueAt,
      Value<DateTime?> lastReviewedAt,
      Value<int> rowid,
    });

class $$ReviewStatesTableFilterComposer
    extends Composer<_$AppDatabase, $ReviewStatesTable> {
  $$ReviewStatesTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get vocabId => $composableBuilder(
    column: $table.vocabId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get ease => $composableBuilder(
    column: $table.ease,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get intervalDays => $composableBuilder(
    column: $table.intervalDays,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get repetitions => $composableBuilder(
    column: $table.repetitions,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get dueAt => $composableBuilder(
    column: $table.dueAt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get lastReviewedAt => $composableBuilder(
    column: $table.lastReviewedAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ReviewStatesTableOrderingComposer
    extends Composer<_$AppDatabase, $ReviewStatesTable> {
  $$ReviewStatesTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get vocabId => $composableBuilder(
    column: $table.vocabId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get ease => $composableBuilder(
    column: $table.ease,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get intervalDays => $composableBuilder(
    column: $table.intervalDays,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get repetitions => $composableBuilder(
    column: $table.repetitions,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get dueAt => $composableBuilder(
    column: $table.dueAt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get lastReviewedAt => $composableBuilder(
    column: $table.lastReviewedAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ReviewStatesTableAnnotationComposer
    extends Composer<_$AppDatabase, $ReviewStatesTable> {
  $$ReviewStatesTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get vocabId =>
      $composableBuilder(column: $table.vocabId, builder: (column) => column);

  GeneratedColumn<double> get ease =>
      $composableBuilder(column: $table.ease, builder: (column) => column);

  GeneratedColumn<int> get intervalDays => $composableBuilder(
    column: $table.intervalDays,
    builder: (column) => column,
  );

  GeneratedColumn<int> get repetitions => $composableBuilder(
    column: $table.repetitions,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get dueAt =>
      $composableBuilder(column: $table.dueAt, builder: (column) => column);

  GeneratedColumn<DateTime> get lastReviewedAt => $composableBuilder(
    column: $table.lastReviewedAt,
    builder: (column) => column,
  );
}

class $$ReviewStatesTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ReviewStatesTable,
          ReviewState,
          $$ReviewStatesTableFilterComposer,
          $$ReviewStatesTableOrderingComposer,
          $$ReviewStatesTableAnnotationComposer,
          $$ReviewStatesTableCreateCompanionBuilder,
          $$ReviewStatesTableUpdateCompanionBuilder,
          (
            ReviewState,
            BaseReferences<_$AppDatabase, $ReviewStatesTable, ReviewState>,
          ),
          ReviewState,
          PrefetchHooks Function()
        > {
  $$ReviewStatesTableTableManager(_$AppDatabase db, $ReviewStatesTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ReviewStatesTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ReviewStatesTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ReviewStatesTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> vocabId = const Value.absent(),
                Value<double> ease = const Value.absent(),
                Value<int> intervalDays = const Value.absent(),
                Value<int> repetitions = const Value.absent(),
                Value<DateTime> dueAt = const Value.absent(),
                Value<DateTime?> lastReviewedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ReviewStatesCompanion(
                vocabId: vocabId,
                ease: ease,
                intervalDays: intervalDays,
                repetitions: repetitions,
                dueAt: dueAt,
                lastReviewedAt: lastReviewedAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String vocabId,
                required double ease,
                required int intervalDays,
                required int repetitions,
                required DateTime dueAt,
                Value<DateTime?> lastReviewedAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ReviewStatesCompanion.insert(
                vocabId: vocabId,
                ease: ease,
                intervalDays: intervalDays,
                repetitions: repetitions,
                dueAt: dueAt,
                lastReviewedAt: lastReviewedAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ReviewStatesTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ReviewStatesTable,
      ReviewState,
      $$ReviewStatesTableFilterComposer,
      $$ReviewStatesTableOrderingComposer,
      $$ReviewStatesTableAnnotationComposer,
      $$ReviewStatesTableCreateCompanionBuilder,
      $$ReviewStatesTableUpdateCompanionBuilder,
      (
        ReviewState,
        BaseReferences<_$AppDatabase, $ReviewStatesTable, ReviewState>,
      ),
      ReviewState,
      PrefetchHooks Function()
    >;
typedef $$AiCacheTableCreateCompanionBuilder =
    AiCacheCompanion Function({
      required String key,
      required String value,
      required DateTime createdAt,
      Value<int> rowid,
    });
typedef $$AiCacheTableUpdateCompanionBuilder =
    AiCacheCompanion Function({
      Value<String> key,
      Value<String> value,
      Value<DateTime> createdAt,
      Value<int> rowid,
    });

class $$AiCacheTableFilterComposer
    extends Composer<_$AppDatabase, $AiCacheTable> {
  $$AiCacheTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$AiCacheTableOrderingComposer
    extends Composer<_$AppDatabase, $AiCacheTable> {
  $$AiCacheTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get key => $composableBuilder(
    column: $table.key,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get value => $composableBuilder(
    column: $table.value,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$AiCacheTableAnnotationComposer
    extends Composer<_$AppDatabase, $AiCacheTable> {
  $$AiCacheTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get key =>
      $composableBuilder(column: $table.key, builder: (column) => column);

  GeneratedColumn<String> get value =>
      $composableBuilder(column: $table.value, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$AiCacheTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $AiCacheTable,
          AiCacheData,
          $$AiCacheTableFilterComposer,
          $$AiCacheTableOrderingComposer,
          $$AiCacheTableAnnotationComposer,
          $$AiCacheTableCreateCompanionBuilder,
          $$AiCacheTableUpdateCompanionBuilder,
          (
            AiCacheData,
            BaseReferences<_$AppDatabase, $AiCacheTable, AiCacheData>,
          ),
          AiCacheData,
          PrefetchHooks Function()
        > {
  $$AiCacheTableTableManager(_$AppDatabase db, $AiCacheTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$AiCacheTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$AiCacheTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$AiCacheTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> key = const Value.absent(),
                Value<String> value = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => AiCacheCompanion(
                key: key,
                value: value,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String key,
                required String value,
                required DateTime createdAt,
                Value<int> rowid = const Value.absent(),
              }) => AiCacheCompanion.insert(
                key: key,
                value: value,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$AiCacheTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $AiCacheTable,
      AiCacheData,
      $$AiCacheTableFilterComposer,
      $$AiCacheTableOrderingComposer,
      $$AiCacheTableAnnotationComposer,
      $$AiCacheTableCreateCompanionBuilder,
      $$AiCacheTableUpdateCompanionBuilder,
      (AiCacheData, BaseReferences<_$AppDatabase, $AiCacheTable, AiCacheData>),
      AiCacheData,
      PrefetchHooks Function()
    >;
typedef $$HighlightsTableCreateCompanionBuilder =
    HighlightsCompanion Function({
      required String id,
      required String bookId,
      required String paragraphId,
      required DateTime createdAt,
      Value<int> rowid,
    });
typedef $$HighlightsTableUpdateCompanionBuilder =
    HighlightsCompanion Function({
      Value<String> id,
      Value<String> bookId,
      Value<String> paragraphId,
      Value<DateTime> createdAt,
      Value<int> rowid,
    });

class $$HighlightsTableFilterComposer
    extends Composer<_$AppDatabase, $HighlightsTable> {
  $$HighlightsTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get bookId => $composableBuilder(
    column: $table.bookId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get paragraphId => $composableBuilder(
    column: $table.paragraphId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$HighlightsTableOrderingComposer
    extends Composer<_$AppDatabase, $HighlightsTable> {
  $$HighlightsTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get bookId => $composableBuilder(
    column: $table.bookId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get paragraphId => $composableBuilder(
    column: $table.paragraphId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$HighlightsTableAnnotationComposer
    extends Composer<_$AppDatabase, $HighlightsTable> {
  $$HighlightsTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get bookId =>
      $composableBuilder(column: $table.bookId, builder: (column) => column);

  GeneratedColumn<String> get paragraphId => $composableBuilder(
    column: $table.paragraphId,
    builder: (column) => column,
  );

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$HighlightsTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $HighlightsTable,
          Highlight,
          $$HighlightsTableFilterComposer,
          $$HighlightsTableOrderingComposer,
          $$HighlightsTableAnnotationComposer,
          $$HighlightsTableCreateCompanionBuilder,
          $$HighlightsTableUpdateCompanionBuilder,
          (
            Highlight,
            BaseReferences<_$AppDatabase, $HighlightsTable, Highlight>,
          ),
          Highlight,
          PrefetchHooks Function()
        > {
  $$HighlightsTableTableManager(_$AppDatabase db, $HighlightsTable table)
    : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$HighlightsTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$HighlightsTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$HighlightsTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> bookId = const Value.absent(),
                Value<String> paragraphId = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => HighlightsCompanion(
                id: id,
                bookId: bookId,
                paragraphId: paragraphId,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String bookId,
                required String paragraphId,
                required DateTime createdAt,
                Value<int> rowid = const Value.absent(),
              }) => HighlightsCompanion.insert(
                id: id,
                bookId: bookId,
                paragraphId: paragraphId,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$HighlightsTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $HighlightsTable,
      Highlight,
      $$HighlightsTableFilterComposer,
      $$HighlightsTableOrderingComposer,
      $$HighlightsTableAnnotationComposer,
      $$HighlightsTableCreateCompanionBuilder,
      $$HighlightsTableUpdateCompanionBuilder,
      (Highlight, BaseReferences<_$AppDatabase, $HighlightsTable, Highlight>),
      Highlight,
      PrefetchHooks Function()
    >;
typedef $$ReadingBookmarksTableCreateCompanionBuilder =
    ReadingBookmarksCompanion Function({
      required String id,
      required String bookId,
      Value<String?> paragraphId,
      Value<int> textOffset,
      Value<int?> pdfPage,
      Value<double?> pdfFraction,
      Value<String?> legacyUnit,
      Value<int?> legacyIndex,
      Value<String> excerpt,
      required DateTime createdAt,
      Value<int> rowid,
    });
typedef $$ReadingBookmarksTableUpdateCompanionBuilder =
    ReadingBookmarksCompanion Function({
      Value<String> id,
      Value<String> bookId,
      Value<String?> paragraphId,
      Value<int> textOffset,
      Value<int?> pdfPage,
      Value<double?> pdfFraction,
      Value<String?> legacyUnit,
      Value<int?> legacyIndex,
      Value<String> excerpt,
      Value<DateTime> createdAt,
      Value<int> rowid,
    });

class $$ReadingBookmarksTableFilterComposer
    extends Composer<_$AppDatabase, $ReadingBookmarksTable> {
  $$ReadingBookmarksTableFilterComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnFilters<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get bookId => $composableBuilder(
    column: $table.bookId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get paragraphId => $composableBuilder(
    column: $table.paragraphId,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get textOffset => $composableBuilder(
    column: $table.textOffset,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get pdfPage => $composableBuilder(
    column: $table.pdfPage,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<double> get pdfFraction => $composableBuilder(
    column: $table.pdfFraction,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get legacyUnit => $composableBuilder(
    column: $table.legacyUnit,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<int> get legacyIndex => $composableBuilder(
    column: $table.legacyIndex,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<String> get excerpt => $composableBuilder(
    column: $table.excerpt,
    builder: (column) => ColumnFilters(column),
  );

  ColumnFilters<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnFilters(column),
  );
}

class $$ReadingBookmarksTableOrderingComposer
    extends Composer<_$AppDatabase, $ReadingBookmarksTable> {
  $$ReadingBookmarksTableOrderingComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  ColumnOrderings<String> get id => $composableBuilder(
    column: $table.id,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get bookId => $composableBuilder(
    column: $table.bookId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get paragraphId => $composableBuilder(
    column: $table.paragraphId,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get textOffset => $composableBuilder(
    column: $table.textOffset,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get pdfPage => $composableBuilder(
    column: $table.pdfPage,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<double> get pdfFraction => $composableBuilder(
    column: $table.pdfFraction,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get legacyUnit => $composableBuilder(
    column: $table.legacyUnit,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<int> get legacyIndex => $composableBuilder(
    column: $table.legacyIndex,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<String> get excerpt => $composableBuilder(
    column: $table.excerpt,
    builder: (column) => ColumnOrderings(column),
  );

  ColumnOrderings<DateTime> get createdAt => $composableBuilder(
    column: $table.createdAt,
    builder: (column) => ColumnOrderings(column),
  );
}

class $$ReadingBookmarksTableAnnotationComposer
    extends Composer<_$AppDatabase, $ReadingBookmarksTable> {
  $$ReadingBookmarksTableAnnotationComposer({
    required super.$db,
    required super.$table,
    super.joinBuilder,
    super.$addJoinBuilderToRootComposer,
    super.$removeJoinBuilderFromRootComposer,
  });
  GeneratedColumn<String> get id =>
      $composableBuilder(column: $table.id, builder: (column) => column);

  GeneratedColumn<String> get bookId =>
      $composableBuilder(column: $table.bookId, builder: (column) => column);

  GeneratedColumn<String> get paragraphId => $composableBuilder(
    column: $table.paragraphId,
    builder: (column) => column,
  );

  GeneratedColumn<int> get textOffset => $composableBuilder(
    column: $table.textOffset,
    builder: (column) => column,
  );

  GeneratedColumn<int> get pdfPage =>
      $composableBuilder(column: $table.pdfPage, builder: (column) => column);

  GeneratedColumn<double> get pdfFraction => $composableBuilder(
    column: $table.pdfFraction,
    builder: (column) => column,
  );

  GeneratedColumn<String> get legacyUnit => $composableBuilder(
    column: $table.legacyUnit,
    builder: (column) => column,
  );

  GeneratedColumn<int> get legacyIndex => $composableBuilder(
    column: $table.legacyIndex,
    builder: (column) => column,
  );

  GeneratedColumn<String> get excerpt =>
      $composableBuilder(column: $table.excerpt, builder: (column) => column);

  GeneratedColumn<DateTime> get createdAt =>
      $composableBuilder(column: $table.createdAt, builder: (column) => column);
}

class $$ReadingBookmarksTableTableManager
    extends
        RootTableManager<
          _$AppDatabase,
          $ReadingBookmarksTable,
          ReadingBookmark,
          $$ReadingBookmarksTableFilterComposer,
          $$ReadingBookmarksTableOrderingComposer,
          $$ReadingBookmarksTableAnnotationComposer,
          $$ReadingBookmarksTableCreateCompanionBuilder,
          $$ReadingBookmarksTableUpdateCompanionBuilder,
          (
            ReadingBookmark,
            BaseReferences<
              _$AppDatabase,
              $ReadingBookmarksTable,
              ReadingBookmark
            >,
          ),
          ReadingBookmark,
          PrefetchHooks Function()
        > {
  $$ReadingBookmarksTableTableManager(
    _$AppDatabase db,
    $ReadingBookmarksTable table,
  ) : super(
        TableManagerState(
          db: db,
          table: table,
          createFilteringComposer: () =>
              $$ReadingBookmarksTableFilterComposer($db: db, $table: table),
          createOrderingComposer: () =>
              $$ReadingBookmarksTableOrderingComposer($db: db, $table: table),
          createComputedFieldComposer: () =>
              $$ReadingBookmarksTableAnnotationComposer($db: db, $table: table),
          updateCompanionCallback:
              ({
                Value<String> id = const Value.absent(),
                Value<String> bookId = const Value.absent(),
                Value<String?> paragraphId = const Value.absent(),
                Value<int> textOffset = const Value.absent(),
                Value<int?> pdfPage = const Value.absent(),
                Value<double?> pdfFraction = const Value.absent(),
                Value<String?> legacyUnit = const Value.absent(),
                Value<int?> legacyIndex = const Value.absent(),
                Value<String> excerpt = const Value.absent(),
                Value<DateTime> createdAt = const Value.absent(),
                Value<int> rowid = const Value.absent(),
              }) => ReadingBookmarksCompanion(
                id: id,
                bookId: bookId,
                paragraphId: paragraphId,
                textOffset: textOffset,
                pdfPage: pdfPage,
                pdfFraction: pdfFraction,
                legacyUnit: legacyUnit,
                legacyIndex: legacyIndex,
                excerpt: excerpt,
                createdAt: createdAt,
                rowid: rowid,
              ),
          createCompanionCallback:
              ({
                required String id,
                required String bookId,
                Value<String?> paragraphId = const Value.absent(),
                Value<int> textOffset = const Value.absent(),
                Value<int?> pdfPage = const Value.absent(),
                Value<double?> pdfFraction = const Value.absent(),
                Value<String?> legacyUnit = const Value.absent(),
                Value<int?> legacyIndex = const Value.absent(),
                Value<String> excerpt = const Value.absent(),
                required DateTime createdAt,
                Value<int> rowid = const Value.absent(),
              }) => ReadingBookmarksCompanion.insert(
                id: id,
                bookId: bookId,
                paragraphId: paragraphId,
                textOffset: textOffset,
                pdfPage: pdfPage,
                pdfFraction: pdfFraction,
                legacyUnit: legacyUnit,
                legacyIndex: legacyIndex,
                excerpt: excerpt,
                createdAt: createdAt,
                rowid: rowid,
              ),
          withReferenceMapper: (p0) => p0
              .map((e) => (e.readTable(table), BaseReferences(db, table, e)))
              .toList(),
          prefetchHooksCallback: null,
        ),
      );
}

typedef $$ReadingBookmarksTableProcessedTableManager =
    ProcessedTableManager<
      _$AppDatabase,
      $ReadingBookmarksTable,
      ReadingBookmark,
      $$ReadingBookmarksTableFilterComposer,
      $$ReadingBookmarksTableOrderingComposer,
      $$ReadingBookmarksTableAnnotationComposer,
      $$ReadingBookmarksTableCreateCompanionBuilder,
      $$ReadingBookmarksTableUpdateCompanionBuilder,
      (
        ReadingBookmark,
        BaseReferences<_$AppDatabase, $ReadingBookmarksTable, ReadingBookmark>,
      ),
      ReadingBookmark,
      PrefetchHooks Function()
    >;

class $AppDatabaseManager {
  final _$AppDatabase _db;
  $AppDatabaseManager(this._db);
  $$BooksTableTableManager get books =>
      $$BooksTableTableManager(_db, _db.books);
  $$ChaptersTableTableManager get chapters =>
      $$ChaptersTableTableManager(_db, _db.chapters);
  $$ParagraphsTableTableManager get paragraphs =>
      $$ParagraphsTableTableManager(_db, _db.paragraphs);
  $$KnownWordsTableTableManager get knownWords =>
      $$KnownWordsTableTableManager(_db, _db.knownWords);
  $$VocabEntriesTableTableManager get vocabEntries =>
      $$VocabEntriesTableTableManager(_db, _db.vocabEntries);
  $$VocabContextsTableTableManager get vocabContexts =>
      $$VocabContextsTableTableManager(_db, _db.vocabContexts);
  $$VocabProfilesTableTableManager get vocabProfiles =>
      $$VocabProfilesTableTableManager(_db, _db.vocabProfiles);
  $$ReviewStatesTableTableManager get reviewStates =>
      $$ReviewStatesTableTableManager(_db, _db.reviewStates);
  $$AiCacheTableTableManager get aiCache =>
      $$AiCacheTableTableManager(_db, _db.aiCache);
  $$HighlightsTableTableManager get highlights =>
      $$HighlightsTableTableManager(_db, _db.highlights);
  $$ReadingBookmarksTableTableManager get readingBookmarks =>
      $$ReadingBookmarksTableTableManager(_db, _db.readingBookmarks);
}
