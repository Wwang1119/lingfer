import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:crypto/crypto.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:http/http.dart' as http;

import '../../../core/books/catalog_epub_ids.dart';
import '../../../core/errors/app_error.dart';
import '../../importer/data/import_service.dart';
import 'booklist_item.dart';

export 'booklist_item.dart';

class BooklistDownloadCancelToken {
  final _done = Completer<void>();
  bool get isCancelled => _done.isCompleted;
  void cancel() {
    if (!isCancelled) _done.complete();
  }
}

const _invalid = LingferError(
  kind: LingferErrorKind.corruptedFile,
  userMessage: '书籍文件与书目不符，未加入书架。请重试或更新应用。',
);

class BooklistRepository {
  BooklistRepository({
    required ImportService importService,
    http.Client? httpClient,
    this.timeout = const Duration(seconds: 30),
    this.mirror = const String.fromEnvironment('LINGFER_CATALOG_BASE_URL'),
  }) : _importService = importService,
       _httpClient = httpClient ?? http.Client();

  final ImportService _importService;
  final http.Client _httpClient;
  final Duration timeout;
  final String mirror;
  final _active = <BooklistDownloadCancelToken>{};

  void dispose() {
    for (final token in _active) {
      token.cancel();
    }
    _httpClient.close();
  }

  Future<List<BooklistItem>> loadCatalog() async {
    final raw = await rootBundle.loadString('assets/books/booklist.json');
    final decoded = (jsonDecode(raw) as List).cast<Map<String, dynamic>>();
    final ids = <String>{};
    final hashes = <String>{};
    return decoded
        .map((row) {
          final item = BooklistItem.fromJson(row);
          if (!ids.add(item.id) ||
              !item.hashes.every(hashes.add) ||
              catalogEpubIds[item.digest] != item.id) {
            throw const FormatException('书目版本不一致');
          }
          if (mirror.isEmpty || item.chapterCount == 1) return item;
          final uri = Uri.parse(mirror);
          if (uri.hasQuery || uri.hasFragment || !uri.path.endsWith('/')) {
            throw const FormatException('请提供有效的书目目录地址');
          }
          return item.asDownload(uri.resolve('${item.id}.epub'));
        })
        .toList(growable: false);
  }

  Future<String> addCatalogBookToLibrary(BooklistItem item) async {
    final id = await addCatalogBookCancelable(item);
    if (id == null) throw const ImportCancelled();
    return id;
  }

  Future<String?> addCatalogBookCancelable(
    BooklistItem item, {
    BooklistDownloadCancelToken? cancelToken,
  }) async {
    final token = cancelToken ?? BooklistDownloadCancelToken();
    if (token.isCancelled) return null;
    _active.add(token);
    try {
      if (item.hasIntegrityInfo) {
        final existing = await _importService.findExistingEdition(item.hashes);
        if (token.isCancelled) return null;
        if (existing != null) return existing;
      }
      final Uint8List bytes;
      if (item.isBundled) {
        if (!item.isSafeAsset || !item.hasIntegrityInfo) throw _invalid;
        final data = await rootBundle.load(item.bundledAsset!);
        bytes = data.buffer.asUint8List(data.offsetInBytes, data.lengthInBytes);
      } else {
        if (!item.isSafeDownload || !item.hasIntegrityInfo) throw _invalid;
        bytes = await _download(item, token);
      }
      if (token.isCancelled) return null;
      if (bytes.length != item.byteLength ||
          sha256.convert(bytes).toString() != item.digest) {
        throw _invalid;
      }
      return await _importService.importEpubBytes(
        bytes: bytes,
        overrideTitle: item.title,
        overrideAuthor: item.author,
        cancelled: () => token.isCancelled,
      );
    } on ImportCancelled {
      return null;
    } finally {
      _active.remove(token);
    }
  }

  Future<Uint8List> _download(
    BooklistItem item,
    BooklistDownloadCancelToken token,
  ) async {
    final abort = Completer<void>();
    StreamIterator<List<int>>? iterator;
    Future<Uint8List> transfer() async {
      final request = http.AbortableRequest(
        'GET',
        Uri.parse(item.downloadUrl!),
        abortTrigger: abort.future,
      )..followRedirects = false;
      final response = await _httpClient.send(request);
      if (abort.isCompleted ||
          response.statusCode != 200 ||
          (response.contentLength != null &&
              response.contentLength != item.byteLength)) {
        unawaited(
          response.stream.listen((_) {}, onError: (Object _) {}).cancel(),
        );
        if (abort.isCompleted) throw const ImportCancelled();
        if (response.statusCode != 200) {
          throw const LingferError(
            kind: LingferErrorKind.upstreamFailure,
            userMessage: '下载暂不可用，请稍后重试。',
          );
        }
        throw _invalid;
      }
      final bytes = BytesBuilder(copy: false);
      final stream = iterator = StreamIterator(response.stream);
      while (await stream.moveNext()) {
        if (abort.isCompleted) throw const ImportCancelled();
        if (stream.current.length + bytes.length > item.byteLength) {
          throw _invalid;
        }
        bytes.add(stream.current);
      }
      return bytes.takeBytes();
    }

    try {
      return await Future.any<Uint8List>([
        transfer(),
        token._done.future.then<Uint8List>(
          (_) => throw const ImportCancelled(),
        ),
      ]).timeout(timeout);
    } on TimeoutException {
      throw const LingferError(
        kind: LingferErrorKind.timeout,
        userMessage: '下载超时，请重试。',
      );
    } on ImportCancelled {
      rethrow;
    } on LingferError {
      rethrow;
    } catch (error) {
      throw LingferError(
        kind: LingferErrorKind.offline,
        userMessage: '需要联网下载',
        cause: error,
      );
    } finally {
      abort.complete();
      unawaited(iterator?.cancel().catchError((Object _) {}));
    }
  }
}

final booklistRepositoryProvider = Provider<BooklistRepository>((ref) {
  final repo = BooklistRepository(
    importService: ref.watch(importServiceProvider),
  );
  ref.onDispose(repo.dispose);
  return repo;
});

final booklistCatalogProvider = FutureProvider<List<BooklistItem>>(
  (ref) => ref.watch(booklistRepositoryProvider).loadCatalog(),
);
