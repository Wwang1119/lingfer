import 'dart:async';
import 'dart:convert';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../domain/auth_models.dart';

const invalidAccountResponse = AuthException(
  code: AuthErrorCode.serverError,
  userMessage: '账号服务返回异常，请稍后重试。',
);

/// Account and learning requests never follow redirects with a session token.
/// The same deadline covers DNS, response headers and the complete body.
Future<({int status, Map<String, dynamic> data})> sendAccountJson({
  required http.Client client,
  required String method,
  required Uri uri,
  required Duration timeout,
  Map<String, dynamic>? body,
  String? accessToken,
  int maxBytes = 64 * 1024,
  int? syncProtocol,
  Future<void>? cancel,
}) async {
  final abort = Completer<void>();
  StreamIterator<List<int>>? iterator;
  Future<({int status, Map<String, dynamic> data})> send() async {
    final request =
        http.AbortableRequest(method, uri, abortTrigger: abort.future)
          ..followRedirects = false
          ..headers.addAll({
            'Accept': 'application/json',
            if (syncProtocol != null) 'X-Lingfer-Sync': '$syncProtocol',
            if (accessToken != null && accessToken.isNotEmpty)
              'Authorization': 'Bearer $accessToken',
          });
    if (body != null) {
      request.headers['Content-Type'] = 'application/json; charset=utf-8';
      request.bodyBytes = utf8.encode(jsonEncode(body));
    }
    final result = await client.send(request);
    if (abort.isCompleted ||
        (result.contentLength ?? 0) > maxBytes ||
        (result.statusCode >= 300 && result.statusCode < 400)) {
      unawaited(
        result.stream
            .listen((_) {}, onError: (Object _) {})
            .cancel()
            .catchError((Object _) {}),
      );
      throw invalidAccountResponse;
    }
    final chunks = iterator = StreamIterator(result.stream);
    final data = BytesBuilder(copy: false);
    while (await chunks.moveNext()) {
      if (abort.isCompleted || data.length + chunks.current.length > maxBytes) {
        throw invalidAccountResponse;
      }
      data.add(chunks.current);
    }
    Map<String, dynamic>? obj;
    try {
      final decoded = jsonDecode(utf8.decode(data.takeBytes()));
      if (decoded is Map<String, dynamic>) obj = decoded;
    } on FormatException {
      // Still report a non-JSON 401/429/5xx by status.
    }
    if (obj == null && result.statusCode < 400) throw invalidAccountResponse;
    return (status: result.statusCode, data: obj ?? <String, dynamic>{});
  }

  try {
    return await Future.any([
      send(),
      if (cancel != null)
        cancel.then<Never>(
          (_) => throw const AuthException(
            code: AuthErrorCode.network,
            userMessage: '请求已取消。',
          ),
        ),
    ]).timeout(timeout);
  } on AuthException {
    rethrow;
  } on TimeoutException {
    throw const AuthException(
      code: AuthErrorCode.network,
      userMessage: '连接账号服务超时，请检查网络后重试',
    );
  } catch (_) {
    throw const AuthException(
      code: AuthErrorCode.network,
      userMessage: '无法连接账号服务，请检查网络后重试',
    );
  } finally {
    abort.complete();
    unawaited(iterator?.cancel().catchError((Object _) {}));
  }
}
