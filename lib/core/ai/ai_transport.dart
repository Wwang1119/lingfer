part of 'ai_client.dart';

/// A screen or queue may cancel its own request without closing the HTTP
/// client used by other readers, vocabulary cards and OCR sessions.
class AiCancellation {
  bool _cancelled = false;
  bool get isCancelled => _cancelled;
  final _pending = <VoidCallback>{};

  void cancel() {
    if (_cancelled) return;
    _cancelled = true;
    for (final abort in _pending.toList()) {
      abort();
    }
    _pending.clear();
  }
}

class _AiOperation {
  _AiOperation(this.client, this.cancellation)
    : revision = client.consentRevision.value;
  final AiClient client;
  final AiCancellation? cancellation;
  final int revision;
  Completer<void>? _abort;
  StreamIterator<String>? _reader;

  void check() {
    if (client._closed || revision != client.consentRevision.value) {
      throw const LingferError(
        kind: LingferErrorKind.unconfiguredAi,
        userMessage: LingferAiStatusStrings.aliyunConsentOff,
      );
    }
    if (cancellation?.isCancelled == true) {
      throw const LingferError(
        kind: LingferErrorKind.unconfiguredAi,
        userMessage: '请求已停止。',
      );
    }
  }

  http.Request request(BuiltAiHttpSpec spec) {
    check();
    client._checkAliyunConsent();
    final abort = _abort = Completer<void>();
    client.consentRevision.addListener(_stop);
    cancellation?._pending.add(_stop);
    return http.AbortableRequest('POST', spec.uri, abortTrigger: abort.future)
      ..followRedirects = false
      ..headers.addAll(spec.headers)
      ..body = spec.body;
  }

  /// AbortableRequest stops IOClient. Also wake our own waits for transports
  /// that already handed back a body or do not implement abortTrigger.
  Future<http.StreamedResponse> send(
    BuiltAiHttpSpec spec,
    Duration timeout, {
    bool streaming = false,
  }) {
    final wire = request(spec);
    final abort = _abort!;
    final sending = client._httpClient.send(wire).then((response) {
      if (abort.isCompleted) unawaited(_discard(response));
      return response;
    });
    // Keep a parallel translation slot occupied until the transport has
    // acknowledged the abort. Otherwise rapid scrolling can exceed its cap.
    if (!streaming) return sending.timeout(timeout);
    return Future.any<http.StreamedResponse>([
      sending,
      abort.future.then((_) => throw http.ClientException('Stopped')),
    ]).timeout(timeout);
  }

  Future<void> _discard(http.StreamedResponse response) async {
    try {
      await response.stream.listen(null, onError: (Object _) {}).cancel();
    } catch (_) {
      // The owning request already finished or timed out.
    }
  }

  StreamIterator<String> read(Stream<String> source) {
    check();
    return _reader = StreamIterator(source);
  }

  Future<void> _cancel(StreamIterator<String> reader) async {
    try {
      await reader.cancel();
    } catch (_) {
      // A slow or failed transport cleanup cannot delay another attempt.
    }
  }

  void _stop() {
    final reader = _reader;
    _reader = null;
    if (reader != null) unawaited(_cancel(reader));
    final current = _abort;
    if (current != null && !current.isCompleted) current.complete();
  }

  void finishAttempt() {
    client.consentRevision.removeListener(_stop);
    cancellation?._pending.remove(_stop);
    _stop();
    _abort = null;
  }
}

extension _AiTransport on AiClient {
  Stream<List<int>> _bounded(Stream<List<int>> source) {
    var count = 0;
    // Preserve cancellation all the way to the socket. An extra async*
    // layer can wait for another source event after a terminal SSE frame.
    return source.map((bytes) {
      count += bytes.length;
      if (count > 512 * 1024) throw const FormatException('Response too large');
      return bytes;
    });
  }

  Future<String> _readBody(
    http.StreamedResponse response,
    _AiOperation operation,
  ) async {
    final reader = operation.read(
      _bounded(response.stream).transform(utf8.decoder),
    );
    final body = StringBuffer();
    while (await reader.moveNext()) {
      operation.check();
      body.write(reader.current);
    }
    operation.check();
    return body.toString();
  }

  Stream<ComprehensionStreamSnapshot<String>> _streamEnvelopeJson({
    required String task,
    required String promptVersion,
    required BookContextEnvelope envelope,
    required String fallbackErrorMsg,
    required _AiOperation operation,
  }) async* {
    final cacheKey = AiCacheKeyGenerator.forComprehension(
      task: task,
      promptVersion: promptVersion,
      bookId: envelope.bookId,
      paragraphHash: envelope.paragraphHash,
      contextHash: envelope.contextHash,
    );
    final cachedMap = tryDecodeCompleteCachedPayload(
      await _vocabDao.getCachedAiResponse(cacheKey),
      task: task,
    );
    operation.check();
    if (cachedMap != null) {
      yield ComprehensionStreamSnapshot<String>(
        value: jsonEncode(cachedMap),
        isDone: true,
        fromCache: true,
      );
      return;
    }

    final spec = await _prepareSpec(
      task: task,
      promptVersion: promptVersion,
      input: envelope.toTaskInputMap(),
      customUserContent: envelope.toXmlUserMessage(),
      stream: true,
    );

    try {
      final streamed = await operation.send(
        spec,
        const Duration(seconds: 28),
        streaming: true,
      );
      operation.check();
      if (streamed.statusCode != 200) {
        final errBody = await _readBody(streamed, operation).timeout(_timeout);
        throw mapAiHttpStatusError(streamed.statusCode, responseBody: errBody);
      }
      final buf = StringBuffer();
      AiUsageMetrics? usage;
      var sawDone = false;
      final lines = operation.read(
        _bounded(
          streamed.stream,
        ).transform(utf8.decoder).transform(const LineSplitter()),
      );
      while (await lines.moveNext().timeout(const Duration(seconds: 25))) {
        final line = lines.current;
        operation.check();
        final frame = AiSseJsonExtractor.parseSseLine(line);
        if (frame == null) continue;
        if (frame.usage != null) usage = frame.usage;
        if (frame.delta != null && frame.delta!.isNotEmpty) {
          buf.write(frame.delta!);
          yield ComprehensionStreamSnapshot<String>(
            value: buf.toString(),
            isDone: false,
            usage: usage,
          );
        }
        if (frame.isDone) {
          sawDone = true;
          break;
        }
      }
      operation.check();
      if (!sawDone) {
        throw const LingferError(
          kind: LingferErrorKind.upstreamFailure,
          userMessage: LingferAiStatusStrings.streamInterrupted,
        );
      }
      final decoded = jsonDecode(buf.toString().trim());
      if (decoded is! Map<String, dynamic> ||
          !isCompleteAiTaskPayload(task, decoded)) {
        throw LingferError(
          kind: LingferErrorKind.upstreamFailure,
          userMessage: fallbackErrorMsg,
        );
      }
      final canonical = jsonEncode(decoded);
      await _vocabDao.putCachedAiResponse(
        key: cacheKey,
        jsonValue: canonical,
        createdAt: DateTime.now(),
      );
      operation.check();
      yield ComprehensionStreamSnapshot<String>(
        value: canonical,
        isDone: true,
        usage: usage,
      );
    } catch (err) {
      if (operation.cancellation?.isCancelled == true) return;
      operation.check();
      throw mapAiTransportException(err, fallbackErrorMsg);
    } finally {
      // DONE terminates the protocol even if a proxy keeps the socket
      // alive. Cancellation cleanup must not delay caching or the next part.
      operation.finishAttempt();
    }
  }

  Future<BuiltAiHttpSpec> _prepareSpec({
    required String task,
    required String promptVersion,
    required Map<String, dynamic> input,
    String? customUserContent,
    bool stream = false,
  }) async {
    // A disabled session must not fall back to a debug credential.
    _checkAliyunConsent();
    var devCreds = const DevAiCredentials();
    if (!isConfigured && kEnableDevAiChannel) {
      devCreds = await _devStore.readAll();
    }
    if (!isConfigured && !devCreds.hasAnyActiveCredential) {
      _checkAliyunConsent();
      throw const LingferError(
        kind: LingferErrorKind.unconfiguredAi,
        userMessage: LingferAiStatusStrings.unconfigured,
      );
    }
    final installId = await getOrCreateInstallId();
    if (!devCreds.hasAnyActiveCredential) _checkAliyunConsent();
    return buildAiHttpSpec(
      isConfigured: isConfigured,
      proxyUrl: _proxyUrl,
      appSecret: _appSecret,
      installId: installId,
      devCreds: devCreds,
      task: task,
      promptVersion: promptVersion,
      input: input,
      customUserContent: customUserContent,
      stream: stream,
    );
  }

  Future<Map<String, dynamic>> _executeTask({
    required String task,
    required String promptVersion,
    required Map<String, dynamic> input,
    required _AiOperation operation,
  }) async {
    operation.check();
    final cacheKey = AiCacheKeyGenerator.generate(
      task: task,
      promptVersion: promptVersion,
      input: jsonEncode(input),
    );
    final cachedMap = tryDecodeCompleteCachedPayload(
      await _vocabDao.getCachedAiResponse(cacheKey),
      task: task,
    );
    operation.check();
    if (cachedMap != null) return cachedMap;

    final spec = await _prepareSpec(
      task: task,
      promptVersion: promptVersion,
      input: input,
    );
    LingferError? lastError;
    for (var attempt = 0; attempt < 2; attempt++) {
      if (!spec.expectsOpenAiEnvelope && _usesAliyun) _checkAliyunConsent();
      try {
        final response = await operation.send(spec, _timeout);
        operation.check();
        final bodyStr = await _readBody(response, operation).timeout(_timeout);
        operation.check();
        if (response.statusCode == 200) {
          final rawJson = jsonDecode(bodyStr);
          final parsed = spec.expectsOpenAiEnvelope
              ? extractOpenAiChoiceJson(rawJson)
              : (rawJson is Map<String, dynamic> ? rawJson : null);
          if (parsed != null && isCompleteAiTaskPayload(task, parsed)) {
            await _vocabDao.putCachedAiResponse(
              key: cacheKey,
              jsonValue: jsonEncode(parsed),
              createdAt: DateTime.now(),
            );
            operation.check();
            return parsed;
          }
          throw const LingferError(
            kind: LingferErrorKind.upstreamFailure,
            userMessage: LingferStrings.contextSenseUnavailable,
          );
        }
        final mapped = mapAiHttpStatusError(
          response.statusCode,
          responseBody: bodyStr,
        );
        if (isNonRetryableAiHttpStatus(response.statusCode)) throw mapped;
        lastError = mapped;
      } catch (err) {
        operation.check();
        final mapped = mapAiTransportException(
          err,
          LingferStrings.contextSenseUnavailable,
        );
        if (!mapped.kind.isRecoverableAiError ||
            mapped.kind == LingferErrorKind.rateLimited ||
            mapped.kind == LingferErrorKind.budgetExceeded ||
            mapped.kind == LingferErrorKind.timeout) {
          throw mapped;
        }
        lastError = mapped;
      } finally {
        operation.finishAttempt();
      }
    }
    throw lastError ??
        const LingferError(
          kind: LingferErrorKind.upstreamFailure,
          userMessage: LingferStrings.contextSenseUnavailable,
        );
  }
}
