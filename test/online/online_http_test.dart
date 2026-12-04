import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_shuffle_alarm/features/online/online.dart';

final remote = Uri.parse('https://upload.wikimedia.org/file.ogg');
const hosts = {'upload.wikimedia.org'};
Matcher code(String value) =>
    isA<OnlineAudioException>().having((e) => e.code, 'code', value);

class StreamingClient extends http.BaseClient {
  StreamingClient(this.handler);
  final Future<http.StreamedResponse> Function(http.BaseRequest) handler;
  @override
  Future<http.StreamedResponse> send(http.BaseRequest request) =>
      handler(request);
}

void main() {
  test(
    'untrusted schemes, ports and host suffixes never reach client',
    () async {
      var calls = 0;
      final api = OnlineHttp(
        client: MockClient((_) async {
          calls++;
          return http.Response('x', 200);
        }),
        userAgent: 'Tests/1.0',
      );
      for (final url in [
        'http://upload.wikimedia.org/a',
        'https://localhost/a',
        'https://upload.wikimedia.org.attacker.test/a',
        'file:///local',
        'https://upload.wikimedia.org:8443/a',
      ]) {
        await expectLater(
          api.get(Uri.parse(url), hosts: hosts, maxBytes: 10),
          throwsA(code('untrusted_url')),
        );
      }
      expect(calls, 0);
    },
  );

  test(
    'redirect to local address is rejected and never followed or retried',
    () async {
      var calls = 0;
      final api = OnlineHttp(
        client: StreamingClient((request) async {
          calls++;
          expect(request.followRedirects, isFalse);
          expect(request.maxRedirects, 0);
          expect(request.headers['User-Agent'], 'Tests/1.0');
          return http.StreamedResponse(
            const Stream.empty(),
            302,
            headers: {'location': 'http://127.0.0.1/admin'},
          );
        }),
        userAgent: 'Tests/1.0',
        delay: (_) async {},
      );
      await expectLater(
        api.get(remote, hosts: hosts, maxBytes: 10),
        throwsA(code('http_302')),
      );
      expect(calls, 1);
    },
  );

  test('HTTP 503/429 retries use bounded backoff then succeed', () async {
    final delays = <Duration>[];
    var calls = 0;
    final api = OnlineHttp(
      client: MockClient((_) async {
        calls++;
        return http.Response(
          'ok',
          calls == 1
              ? 503
              : calls == 2
              ? 429
              : 200,
        );
      }),
      userAgent: 'Tests/1.0',
      delay: (duration) async {
        delays.add(duration);
      },
    );
    expect((await api.get(remote, hosts: hosts, maxBytes: 10)).bytes, [
      111,
      107,
    ]);
    expect(calls, 3);
    expect(delays, [
      const Duration(milliseconds: 250),
      const Duration(milliseconds: 500),
    ]);
  });

  test(
    'transient client failures stop after three attempts, 404 after one',
    () async {
      var calls = 0;
      final api = OnlineHttp(
        client: MockClient((_) async {
          calls++;
          throw http.ClientException('offline');
        }),
        userAgent: 'Tests/1.0',
        delay: (_) async {},
      );
      await expectLater(
        api.get(remote, hosts: hosts, maxBytes: 10),
        throwsA(code('network')),
      );
      expect(calls, 3);
      final missing = OnlineHttp(
        client: MockClient((_) async {
          calls++;
          return http.Response('missing', 404);
        }),
        userAgent: 'Tests/1.0',
        delay: (_) async {},
      );
      await expectLater(
        missing.get(remote, hosts: hosts, maxBytes: 10),
        throwsA(code('http_404')),
      );
      expect(calls, 4);
    },
  );

  test(
    'response cap enforced on headers and streaming without content length',
    () async {
      var calls = 0;
      final api = OnlineHttp(
        client: StreamingClient((_) async {
          calls++;
          return http.StreamedResponse(
            Stream.fromIterable([
              [1, 2],
              [3, 4],
            ]),
            200,
            contentLength: calls == 1 ? 100000 : null,
          );
        }),
        userAgent: 'Tests/1.0',
        delay: (_) async {},
      );
      await expectLater(
        api.get(remote, hosts: hosts, maxBytes: 3),
        throwsA(code('size_limit')),
      );
      await expectLater(
        api.get(remote, hosts: hosts, maxBytes: 3),
        throwsA(code('size_limit')),
      );
      expect(calls, 2, reason: 'Permanent size failures are not retried');
    },
  );

  test(
    'truncated response is retried only to the bounded attempt count',
    () async {
      var calls = 0;
      final api = OnlineHttp(
        client: StreamingClient((_) async {
          calls++;
          return http.StreamedResponse(
            Stream.value([1]),
            200,
            contentLength: 2,
          );
        }),
        userAgent: 'Tests/1.0',
        delay: (_) async {},
      );
      await expectLater(
        api.get(remote, hosts: hosts, maxBytes: 10),
        throwsA(code('truncated_response')),
      );
      expect(calls, 3);
    },
  );

  test(
    'automatically decompressed gzip uses decoded bytes within cap',
    () async {
      final api = OnlineHttp(
        client: StreamingClient(
          (_) async => http.StreamedResponse(
            Stream.value(List.filled(80, 65)),
            200,
            contentLength: 30,
            headers: {
              'content-encoding': 'gzip',
              'content-type': 'application/json',
            },
          ),
        ),
        userAgent: 'Tests/1.0',
      );
      final response = await api.get(remote, hosts: hosts, maxBytes: 100);
      expect(response.bytes, List.filled(80, 65));
      expect(response.contentType, 'application/json');
    },
  );

  test('gzip retains both advertised and decoded byte limits', () async {
    var calls = 0;
    final api = OnlineHttp(
      client: StreamingClient((_) async {
        calls++;
        return http.StreamedResponse(
          Stream.value(List.filled(80, 65)),
          200,
          contentLength: calls == 1 ? 500 : 30,
          headers: {'content-encoding': 'gzip'},
        );
      }),
      userAgent: 'Tests/1.0',
    );
    for (var attempt = 0; attempt < 2; attempt++) {
      await expectLater(
        api.get(remote, hosts: hosts, maxBytes: 50),
        throwsA(code('size_limit')),
      );
    }
    expect(calls, 2, reason: 'Permanent size failures are not retried');
  });

  test('overall request timeout bounds slow headers', () async {
    final lateResponse = Completer<http.StreamedResponse>();
    final api = OnlineHttp(
      client: StreamingClient((request) {
        expect(request, isA<http.Abortable>());
        return lateResponse.future;
      }),
      userAgent: 'Tests/1.0',
      attempts: 1,
      timeout: const Duration(milliseconds: 10),
    );
    await expectLater(
      api.get(remote, hosts: hosts, maxBytes: 10),
      throwsA(code('timeout')),
    );
    lateResponse.complete(http.StreamedResponse(const Stream.empty(), 200));
    await Future<void>.delayed(Duration.zero);
  });

  test('cancellation interrupts a stalled body and does not retry', () async {
    final body = StreamController<List<int>>();
    final started = Completer<void>();
    var calls = 0;
    final token = OnlineCancellation();
    final api = OnlineHttp(
      client: StreamingClient((_) async {
        calls++;
        started.complete();
        return http.StreamedResponse(body.stream, 200);
      }),
      userAgent: 'Tests/1.0',
      delay: (_) async {},
    );
    final result = api.get(
      remote,
      hosts: hosts,
      maxBytes: 10,
      cancellation: token,
    );
    final assertion = expectLater(result, throwsA(isA<OnlineCancelled>()));
    await started.future;
    token.cancel();
    await assertion;
    expect(calls, 1);
    await body.close();
  });

  test('cancellation interrupts backoff without another request', () async {
    final token = OnlineCancellation();
    var calls = 0;
    final delayStarted = Completer<void>();
    final backoff = Completer<void>();
    final api = OnlineHttp(
      client: MockClient((_) async {
        calls++;
        return http.Response('busy', 503);
      }),
      userAgent: 'Tests/1.0',
      delay: (_) {
        delayStarted.complete();
        return backoff.future;
      },
    );
    final result = api.get(
      remote,
      hosts: hosts,
      maxBytes: 10,
      cancellation: token,
    );
    final assertion = expectLater(result, throwsA(isA<OnlineCancelled>()));
    await delayStarted.future;
    token.cancel();
    await assertion;
    expect(calls, 1);
    backoff.complete();
  });
}
