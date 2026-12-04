import 'dart:async';
import 'dart:io';
import 'dart:typed_data';

import 'package:http/http.dart' as http;

import '../domain/online_audio.dart';

class OnlineResponse {
  OnlineResponse(this.bytes, this.contentType);
  final Uint8List bytes;
  final String? contentType;
}

/// Owns no client lifecycle. Production clients must support AbortableRequest
/// (http's IOClient does). Redirects are rejected, including trusted-to-local.
class OnlineHttp {
  OnlineHttp({
    required this.client,
    required this.userAgent,
    this.timeout = const Duration(seconds: 20),
    this.attempts = 3,
    Future<void> Function(Duration)? delay,
  }) : _delay = delay ?? Future<void>.delayed {
    if (attempts < 1 ||
        attempts > 3 ||
        timeout <= Duration.zero ||
        timeout > const Duration(seconds: 60) ||
        userAgent.trim().isEmpty ||
        userAgent.contains('\n') ||
        userAgent.contains('\r')) {
      throw ArgumentError('Invalid HTTP policy');
    }
  }
  final http.Client client;
  final String userAgent;
  final Duration timeout;
  final int attempts;
  final Future<void> Function(Duration) _delay;

  Future<OnlineResponse> get(
    Uri uri, {
    required Set<String> hosts,
    required int maxBytes,
    OnlineCancellation? cancellation,
  }) async {
    final token = cancellation ?? OnlineCancellation();
    if (!trustedHttps(uri, hosts)) {
      throw const OnlineAudioException('untrusted_url');
    }
    if (maxBytes < 1 || maxBytes > 64 * 1024 * 1024) {
      throw ArgumentError.value(maxBytes);
    }
    for (var attempt = 0; ; attempt++) {
      token.check();
      try {
        return await _once(uri, maxBytes, token);
      } on OnlineAudioException catch (error) {
        if (!error.transient || attempt + 1 >= attempts) rethrow;
        await token.bind(_delay(Duration(milliseconds: 250 * (1 << attempt))));
      }
    }
  }

  Future<OnlineResponse> _once(
    Uri uri,
    int maxBytes,
    OnlineCancellation token,
  ) async {
    final abort = Completer<void>();
    final result = Completer<OnlineResponse>();
    StreamSubscription<List<int>>? subscription;
    void stop(OnlineAudioException error) {
      if (!abort.isCompleted) abort.complete();
      if (!result.isCompleted) result.completeError(error);
    }

    final unsubscribe = token.listen(() => stop(const OnlineCancelled()));
    final timer = Timer(
      timeout,
      () => stop(const OnlineAudioException('timeout', transient: true)),
    );
    final request =
        http.AbortableRequest('GET', uri, abortTrigger: abort.future)
          ..followRedirects = false
          ..maxRedirects = 0
          ..headers['User-Agent'] = userAgent;
    Future<void> receive() async {
      try {
        final response = await client.send(request);
        if (result.isCompleted) {
          await response.stream.listen((_) {}).cancel();
          return;
        }
        if (response.statusCode != 200) {
          await response.stream.listen((_) {}).cancel();
          stop(
            OnlineAudioException(
              'http_${response.statusCode}',
              transient:
                  response.statusCode == 408 ||
                  response.statusCode == 429 ||
                  response.statusCode >= 500 && response.statusCode <= 599,
            ),
          );
          return;
        }
        final declared = response.contentLength;
        // IOClient automatically decompresses gzip but retains the wire
        // Content-Length/Content-Encoding headers. Only an identity body can
        // be compared byte-for-byte with that declared transfer length.
        final encoding = response.headers[HttpHeaders.contentEncodingHeader]
            ?.trim()
            .toLowerCase();
        final identityBody = encoding == null || encoding == 'identity';
        if (declared != null && (declared < 1 || declared > maxBytes)) {
          await response.stream.listen((_) {}).cancel();
          stop(const OnlineAudioException('size_limit'));
          return;
        }
        final builder = BytesBuilder(copy: false);
        subscription = response.stream.listen(
          (chunk) {
            if (result.isCompleted) return;
            if (builder.length + chunk.length > maxBytes) {
              stop(const OnlineAudioException('size_limit'));
            } else {
              builder.add(chunk);
            }
          },
          onError: (Object error, StackTrace stack) {
            stop(
              OnlineAudioException(
                'network',
                transient:
                    error is http.ClientException || error is IOException,
              ),
            );
          },
          onDone: () {
            if (result.isCompleted) return;
            if (builder.isEmpty ||
                identityBody &&
                    declared != null &&
                    builder.length != declared) {
              stop(
                const OnlineAudioException(
                  'truncated_response',
                  transient: true,
                ),
              );
            } else {
              result.complete(
                OnlineResponse(
                  builder.takeBytes(),
                  response.headers['content-type']
                      ?.split(';')
                      .first
                      .trim()
                      .toLowerCase(),
                ),
              );
            }
          },
          cancelOnError: true,
        );
      } on http.ClientException {
        stop(const OnlineAudioException('network', transient: true));
      } on Exception {
        stop(const OnlineAudioException('network', transient: true));
      }
    }

    unawaited(receive());
    try {
      return await result.future;
    } finally {
      timer.cancel();
      unsubscribe();
      if (!abort.isCompleted) abort.complete();
      await subscription?.cancel();
    }
  }
}
