import 'dart:convert';
import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../app/strings.dart';
import '../../../core/errors/app_error.dart';
import '../../importer/data/import_service.dart';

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
  });

  factory BooklistItem.fromJson(Map<String, dynamic> json) {
    return BooklistItem(
      id: json['id'] as String,
      title: json['title'] as String,
      author: json['author'] as String,
      tier: json['tier'] as String,
      glossPer1k: (json['glossPer1k'] as num).toDouble(),
      summaryZh: json['summaryZh'] as String,
      sourceUrl: json['sourceUrl'] as String,
      bundledAsset: json['bundledAsset'] as String?,
      downloadUrl: json['downloadUrl'] as String?,
    );
  }

  final String id;
  final String title;
  final String author;
  final String tier;
  final double glossPer1k;
  final String summaryZh;
  final String sourceUrl;
  final String? bundledAsset;
  final String? downloadUrl;

  bool get isBundled => bundledAsset != null && bundledAsset!.isNotEmpty;

  String get tierLabel {
    switch (tier) {
      case 'cet4':
        return LingferStrings.levelCet4;
      case 'cet6':
        return LingferStrings.levelCet6;
      default:
        return '${LingferStrings.levelKy} / ${LingferStrings.levelIelts}';
    }
  }
}

/// Cooperative cancellation token for remote curated book downloads (`G1.4`).
class BooklistDownloadCancelToken {
  bool _cancelled = false;
  bool get isCancelled => _cancelled;
  void cancel() => _cancelled = true;
}

/// Manages the 12 curated public-domain English books (`T4.3` & `G1.4`).
class BooklistRepository {
  BooklistRepository({
    required ImportService importService,
    http.Client? httpClient,
  })  : _importService = importService,
        _httpClient = httpClient ?? http.Client();

  final ImportService _importService;
  final http.Client _httpClient;

  Future<List<BooklistItem>> loadCatalog() async {
    final raw = await rootBundle.loadString('assets/books/booklist.json');
    final decoded = jsonDecode(raw) as List<dynamic>;
    return decoded
        .cast<Map<String, dynamic>>()
        .map(BooklistItem.fromJson)
        .toList(growable: false);
  }

  Future<String> addCatalogBookToLibrary(BooklistItem item) async {
    final id = await addCatalogBookCancelable(item);
    return id!;
  }

  Future<String?> addCatalogBookCancelable(
    BooklistItem item, {
    BooklistDownloadCancelToken? cancelToken,
  }) async {
    if (cancelToken?.isCancelled ?? false) return null;
    if (item.isBundled) {
      final byteData = await rootBundle.load(item.bundledAsset!);
      if (cancelToken?.isCancelled ?? false) return null;
      final bytes = byteData.buffer.asUint8List(
        byteData.offsetInBytes,
        byteData.lengthInBytes,
      );
      return _importService.importEpubBytes(
        bytes: bytes,
        overrideTitle: item.title,
        overrideAuthor: item.author,
      );
    }

    final url = item.downloadUrl;
    if (url == null || url.isEmpty) {
      throw const LingferError(
        kind: LingferErrorKind.offline,
        userMessage: '需要联网下载',
      );
    }

    try {
      final response = await _httpClient
          .get(Uri.parse(url))
          .timeout(const Duration(seconds: 20));
      if (cancelToken?.isCancelled ?? false) return null;
      if (response.statusCode != 200 || response.bodyBytes.isEmpty) {
        throw const LingferError(
          kind: LingferErrorKind.offline,
          userMessage: '需要联网下载',
        );
      }
      return _importService.importEpubBytes(
        bytes: response.bodyBytes,
        overrideTitle: item.title,
        overrideAuthor: item.author,
      );
    } on SocketException catch (err) {
      throw LingferError(
        kind: LingferErrorKind.offline,
        userMessage: '需要联网下载',
        cause: err,
      );
    } catch (err) {
      if (err is LingferError) {
        rethrow;
      }
      throw LingferError(
        kind: LingferErrorKind.offline,
        userMessage: '需要联网下载',
        cause: err,
      );
    }
  }
}

final booklistRepositoryProvider = Provider<BooklistRepository>((ref) {
  return BooklistRepository(importService: ref.watch(importServiceProvider));
});

final booklistCatalogProvider = FutureProvider<List<BooklistItem>>(
  (ref) => ref.watch(booklistRepositoryProvider).loadCatalog(),
);
