import 'package:flutter/foundation.dart';

import '../../../app/strings.dart';
import '../../../core/books/catalog_editions.dart';
import '../../../core/db/app_database.dart';

const maxCatalogBytes = 8 * 1024 * 1024;

bool _validHttps(String? raw) {
  final uri = raw == null ? null : Uri.tryParse(raw);
  return uri != null &&
      uri.scheme == 'https' &&
      uri.host.isNotEmpty &&
      uri.userInfo.isEmpty &&
      !uri.hasFragment;
}

String _searchKey(String s) =>
    s.toLowerCase().replaceAll(RegExp(r"[^a-z0-9\u3400-\u9fff]"), '');

@immutable
class BooklistItem {
  const BooklistItem({
    required this.id,
    required this.title,
    required this.author,
    required this.tier,
    required this.glossPer1k,
    required this.summaryZh,
    required this.sourceUrl,
    this.bundledAsset,
    this.downloadUrl,
    this.titleZh = '',
    this.authorZh = '',
    this.genre = '',
    this.language = '英语原作',
    this.translator,
    this.scope = '',
    this.wordCount = 0,
    this.chapterCount = 0,
    this.preview = '',
    this.digest = '',
    this.byteLength = 0,
    this.alternateHashes = const [],
  });

  factory BooklistItem.fromJson(Map<String, dynamic> json) {
    final item = BooklistItem(
      id: json['id'] as String,
      title: json['title'] as String,
      titleZh: json['titleZh'] as String,
      author: json['author'] as String,
      authorZh: json['authorZh'] as String,
      genre: json['genre'] as String,
      language: json['language'] as String,
      translator: json['translator'] as String?,
      scope: json['scope'] as String,
      wordCount: json['wordCount'] as int,
      chapterCount: json['chapterCount'] as int,
      tier: json['tier'] as String,
      glossPer1k: (json['glossPer1k'] as num).toDouble(),
      summaryZh: json['summaryZh'] as String,
      sourceUrl: json['sourceUrl'] as String,
      bundledAsset: json['bundledAsset'] as String?,
      downloadUrl: json['downloadUrl'] as String?,
      preview: json['preview'] as String,
      digest: json['sha256'] as String,
      byteLength: json['byteLength'] as int,
      alternateHashes: List.unmodifiable(
        (json['alternateHashes'] as List).cast<String>(),
      ),
    );
    if (!RegExp(r'^[a-z0-9-]+$').hasMatch(item.id) ||
        !item.hasIntegrityInfo ||
        item.wordCount < 1 ||
        item.chapterCount < 1 ||
        item.preview.trim().isEmpty ||
        !{'cet4', 'cet6', 'ky_ielts'}.contains(item.tier) ||
        !item.glossPer1k.isFinite ||
        item.glossPer1k < 0 ||
        item.glossPer1k > 1000 ||
        !_validHttps(item.sourceUrl) ||
        (item.isBundled && !item.isSafeAsset) ||
        (!item.isBundled && !item.isSafeDownload) ||
        (item.downloadUrl != null && !item.isSafeDownload)) {
      throw const FormatException('书目数据不完整');
    }
    return item;
  }

  final String id, title, author, titleZh, authorZh, genre, language, scope;
  final String tier, summaryZh, sourceUrl, preview, digest;
  final String? bundledAsset, downloadUrl, translator;
  final double glossPer1k;
  final int wordCount, chapterCount, byteLength;
  final List<String> alternateHashes;
  bool get isBundled => bundledAsset?.isNotEmpty ?? false;
  bool get isSafeAsset => RegExp(
    r'^assets/books/(catalog/)?[a-z0-9_-]+\.epub$',
  ).hasMatch(bundledAsset ?? '');
  bool get isSafeDownload => _validHttps(downloadUrl);
  bool get hasIntegrityInfo =>
      byteLength > 0 &&
      byteLength <= maxCatalogBytes &&
      hashes.every((d) => RegExp(r'^[a-f0-9]{64}$').hasMatch(d));
  Iterable<String> get hashes => [digest, ...alternateHashes];

  String get tierLabel => switch (tier) {
    'cet4' => LingferStrings.levelCet4,
    'cet6' => LingferStrings.levelCet6,
    _ => '${LingferStrings.levelKy} / ${LingferStrings.levelIelts}',
  };

  String get lengthLabel => switch (wordCount) {
    < 10000 => '短篇',
    <= 60000 => '中篇',
    _ => '长篇',
  };

  String get wordLabel => wordCount < 10000
      ? '约 $wordCount 词'
      : '约 ${(wordCount / 10000).toStringAsFixed(1)} 万词';

  bool matches(String query) {
    final key = _searchKey(query);
    return key.isEmpty ||
        [
          title,
          titleZh,
          author,
          authorZh,
          translator ?? '',
        ].any((value) => _searchKey(value).contains(key));
  }

  Book? existing(Iterable<Book> books) {
    for (final hash in hashes) {
      for (final book in books) {
        if (hash.isNotEmpty && book.contentHash == hash) return book;
        // Legacy unversioned catalogs can only match explicit catalog rows.
        if (digest.isEmpty &&
            book.sourceType == 'catalog' &&
            book.title.trim().toLowerCase() == title.trim().toLowerCase()) {
          return book;
        }
      }
    }
    return null;
  }

  bool hasPreviousSample(Iterable<Book> books) => books.any((book) {
    final old = previousEditions[book.contentHash];
    return old != null && old.partial && old.id == id;
  });

  /// Use only for a configured mirror of the exact pinned EPUB.
  BooklistItem asDownload(Uri url) {
    if (!_validHttps(url.toString())) throw ArgumentError('书目下载仅支持 HTTPS');
    return BooklistItem(
      id: id,
      title: title,
      author: author,
      titleZh: titleZh,
      authorZh: authorZh,
      genre: genre,
      language: language,
      translator: translator,
      scope: scope,
      wordCount: wordCount,
      chapterCount: chapterCount,
      tier: tier,
      glossPer1k: glossPer1k,
      summaryZh: summaryZh,
      sourceUrl: sourceUrl,
      downloadUrl: url.toString(),
      preview: preview,
      digest: digest,
      byteLength: byteLength,
      alternateHashes: alternateHashes,
    );
  }
}
