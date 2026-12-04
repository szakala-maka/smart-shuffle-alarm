import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:smart_shuffle_alarm/features/online/online.dart';

Map<String, dynamic> page({
  int id = 1,
  String name = 'CC BY 4.0',
  String licenseUrl = 'https://creativecommons.org/licenses/by/4.0/',
  String artist =
      '<a href="https://example.test/author">Recorder &amp; Author</a>',
  String url = 'https://upload.wikimedia.org/wikipedia/commons/b/b1/Bird.ogg',
  String source = 'https://commons.wikimedia.org/wiki/File:Bird.ogg',
  String mime = 'audio/ogg',
  String mediaType = 'AUDIO',
}) => {
  'pageid': id,
  'ns': 6,
  'title': 'File:Bird.ogg',
  'imageinfo': [
    {
      'url': url,
      'descriptionurl': source,
      'size': 123,
      'mime': mime,
      'mediatype': mediaType,
      'extmetadata': {
        'LicenseShortName': {'value': name},
        'LicenseUrl': {'value': licenseUrl},
        'Artist': {'value': artist},
        'Credit': {'value': '<b>Own work</b>'},
        'Attribution': {'value': 'Recorded outdoors'},
      },
    },
  ],
};

WikimediaCommonsProvider provider(
  List<Object?> pages, {
  void Function(http.Request)? inspect,
}) => WikimediaCommonsProvider(
  OnlineHttp(
    client: MockClient((request) async {
      inspect?.call(request);
      return http.Response(
        jsonEncode({
          'query': {'pages': pages},
        }),
        200,
      );
    }),
    userAgent: 'OnlineUnitTests/1.0',
    delay: (_) async {},
  ),
);

void main() {
  test('official API query requests bounded audio + license metadata without a key', () async {
    final commons = provider(
      [page()],
      inspect: (request) {
        expect(request.url.host, 'commons.wikimedia.org');
        expect(request.url.path, '/w/api.php');
        expect(request.url.queryParameters['generator'], 'search');
        expect(
          request.url.queryParameters['gsrsearch'],
          'birds filetype:audio',
        );
        expect(request.url.queryParameters['gsrnamespace'], '6');
        expect(request.url.queryParameters['gsrlimit'], '10');
        expect(request.url.queryParameters['iiprop'], contains('extmetadata'));
        expect(request.headers.containsKey('Authorization'), isFalse);
      },
    );
    final item = (await commons.search('birds')).single;
    expect(item.id, '1');
    expect(item.license.artist, 'Recorder & Author');
    expect(item.license.credit, 'Own work Recorded outdoors');
    expect(item.attribution, isNot(contains('<a')));
    expect(
      item.expectedSha256,
      isNull,
      reason: 'Commons SHA-1 is not a SHA-256 digest',
    );
  });

  test(
    'explicit CC0, public domain and CC BY are accepted with matching URLs',
    () async {
      final results = await provider([
        page(
          id: 1,
          name: 'CC0',
          licenseUrl: 'https://creativecommons.org/publicdomain/zero/1.0/',
        ),
        page(
          id: 2,
          name: 'Public domain',
          licenseUrl: 'https://creativecommons.org/publicdomain/mark/1.0/',
        ),
        page(
          id: 3,
          name: 'CC BY 3.0',
          licenseUrl: 'https://creativecommons.org/licenses/by/3.0/',
        ),
      ]).search('birds');
      expect(results.map((e) => e.id), ['1', '2', '3']);
    },
  );

  test(
    'SA, NC, unknown and mismatched or insecure license URLs are excluded',
    () async {
      final pages = [
        page(
          name: 'CC BY-SA 4.0',
          licenseUrl: 'https://creativecommons.org/licenses/by-sa/4.0/',
        ),
        page(
          name: 'CC BY-NC 4.0',
          licenseUrl: 'https://creativecommons.org/licenses/by-nc/4.0/',
        ),
        page(name: 'Unknown'),
        page(name: 'Public domain', licenseUrl: ''),
        page(licenseUrl: 'https://creativecommons.org/licenses/by-sa/4.0/'),
        page(
          licenseUrl:
              'https://creativecommons.org.attacker.test/licenses/by/4.0/',
        ),
        page(licenseUrl: 'http://creativecommons.org/licenses/by/4.0/'),
        page(
          licenseUrl: 'https://creativecommons.org/licenses/by/4.0/?nc=true',
        ),
        page(artist: ''),
      ];
      expect(await provider(pages).search('birds'), isEmpty);
    },
  );

  test(
    'malicious URLs, videos and unsupported types are filtered per result',
    () async {
      final results = await provider([
        page(url: 'https://127.0.0.1/local.ogg'),
        page(url: 'https://upload.wikimedia.org.attacker.test/file.ogg'),
        page(source: 'https://localhost/file'),
        page(mime: 'text/html'),
        page(mediaType: 'VIDEO'),
        {'pageid': 42},
        page(id: 7),
        page(id: 7),
      ]).search('birds');
      expect(results.map((e) => e.id), ['7']);
    },
  );

  test(
    'invalid JSON and API errors become explicit provider failures',
    () async {
      for (final body in ['not json', '{"error":{"code":"maxlag"}}']) {
        final commons = WikimediaCommonsProvider(
          OnlineHttp(
            client: MockClient((_) async => http.Response(body, 200)),
            userAgent: 'Tests/1.0',
          ),
        );
        await expectLater(
          commons.search('birds'),
          throwsA(isA<OnlineAudioException>()),
        );
      }
    },
  );

  test('empty, long and overlarge searches reject without a request', () async {
    final commons = provider([], inspect: (_) => fail('Must not request'));
    await expectLater(commons.search(''), throwsArgumentError);
    await expectLater(commons.search('x' * 201), throwsArgumentError);
    await expectLater(commons.search('birds', limit: 11), throwsArgumentError);
  });
}
