import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:scryfall_app/data/sync/bulk_api.dart';

void main() {
  group('BulkApi.fetchSetsCardTotal', () {
    test('sums card_count across a single page', () async {
      final client = MockClient((req) async {
        expect(req.url.toString(), 'https://api.scryfall.com/sets');
        expect(req.headers['User-Agent'], contains('ScryfallApp/'));
        return http.Response(
          jsonEncode({
            'object': 'list',
            'has_more': false,
            'data': [
              {'code': 'aaa', 'card_count': 250},
              {'code': 'bbb', 'card_count': 100},
              {'code': 'ccc'}, // missing count tolerated
            ],
          }),
          200,
        );
      });
      final api = BulkApi(client, appVersion: 'test');
      expect(await api.fetchSetsCardTotal(), 350);
    });

    test('follows next_page while has_more', () async {
      final client = MockClient((req) async {
        if (req.url.queryParameters['page'] == '2') {
          return http.Response(
            jsonEncode({
              'has_more': false,
              'data': [
                {'card_count': 7},
              ],
            }),
            200,
          );
        }
        return http.Response(
          jsonEncode({
            'has_more': true,
            'next_page': 'https://api.scryfall.com/sets?page=2',
            'data': [
              {'card_count': 3},
            ],
          }),
          200,
        );
      });
      final api = BulkApi(client, appVersion: 'test');
      expect(await api.fetchSetsCardTotal(), 10);
    });

    test('throws on non-200', () async {
      final client = MockClient((req) async => http.Response('nope', 503));
      final api = BulkApi(client, appVersion: 'test');
      expect(api.fetchSetsCardTotal(), throwsA(isA<http.ClientException>()));
    });
  });

  group('BulkApi.fetchRevealOrder', () {
    http.Response page(List<Map<String, Object?>> cards, {String? next}) =>
        http.Response(
          jsonEncode({
            'has_more': next != null,
            if (next != null) 'next_page': next,
            'data': cards,
          }),
          200,
        );

    test('pages in order, reading face-level oracle ids', () async {
      final client = MockClient((req) async {
        expect(req.headers['User-Agent'], contains('ScryfallApp/'));
        if (req.url.queryParameters['page'] == '2') {
          return page([
            {'oracle_id': 'c'},
          ]);
        }
        expect(req.url.path, '/cards/search');
        expect(req.url.queryParameters, containsPair('order', 'spoiled'));
        expect(req.url.queryParameters, containsPair('dir', 'desc'));
        expect(
          req.url.queryParameters['q'],
          matches(r'^date>=\d{4}-\d\d-\d\d not:reprint$'),
        );
        return page([
          {'oracle_id': 'a'},
          {
            'card_faces': [
              {'oracle_id': 'b'},
              {'oracle_id': 'b'},
            ],
          },
          {'name': 'no identity'},
        ], next: 'https://api.scryfall.com/cards/search?page=2');
      });
      final api = BulkApi(client, appVersion: 'test');
      expect(await api.fetchRevealOrder(pause: Duration.zero), ['a', 'b', 'c']);
    });

    test('retries a rate-limited page once', () async {
      var calls = 0;
      final client = MockClient(
        (req) async => ++calls == 1
            ? http.Response('slow down', 429)
            : page([
                {'oracle_id': 'a'},
              ]),
      );
      final api = BulkApi(client, appVersion: 'test');
      expect(await api.fetchRevealOrder(pause: Duration.zero), ['a']);
      expect(calls, 2);
    });

    test('throws when still rate-limited', () async {
      var calls = 0;
      final client = MockClient((req) async {
        calls++;
        return http.Response('slow down', 429);
      });
      final api = BulkApi(client, appVersion: 'test');
      await expectLater(
        api.fetchRevealOrder(pause: Duration.zero),
        throwsA(isA<http.ClientException>()),
      );
      expect(calls, 2);
    });
  });

  group('BulkApi.fetchTagsInfo', () {
    test('resolves both tag entries, preferring jsonl', () async {
      final client = MockClient((req) async {
        expect(req.url.toString(), 'https://api.scryfall.com/bulk-data');
        expect(req.headers['User-Agent'], contains('ScryfallApp/'));
        return http.Response(
          jsonEncode({
            'object': 'list',
            'data': [
              {
                'type': 'default_cards',
                'updated_at': '2026-07-17T21:11:17.183+00:00',
                'size': 1,
                'download_uri': 'https://data.scryfall.io/cards.json',
              },
              {
                'type': 'oracle_tags',
                'updated_at': '2026-07-17T21:00:36.823+00:00',
                'size': 18119952,
                'download_uri': 'https://data.scryfall.io/tags.json',
                'jsonl_download_uri': 'https://data.scryfall.io/tags.jsonl.gz',
              },
              {
                'type': 'art_tags',
                'updated_at': '2026-07-17T21:01:20.000+00:00',
                'size': 40000000,
                'download_uri': 'https://data.scryfall.io/art.json',
                'jsonl_download_uri': 'https://data.scryfall.io/art.jsonl.gz',
              },
            ],
          }),
          200,
        );
      });
      final api = BulkApi(client, appVersion: 'test');
      final both = await api.fetchTagsInfo();
      final info = both.oracle;
      expect(info.type, 'oracle_tags');
      expect(
        info.downloadUri.toString(),
        'https://data.scryfall.io/tags.jsonl.gz',
      );
      expect(info.isGzip, isTrue);
      expect(info.updatedAt, '2026-07-17T21:00:36.823+00:00');
      expect(both.art.type, 'art_tags');
      expect(
        both.art.downloadUri.toString(),
        'https://data.scryfall.io/art.jsonl.gz',
      );
    });

    test('throws when the entry is missing', () async {
      final client = MockClient(
        (req) async => http.Response(
          jsonEncode({
            'object': 'list',
            'data': [
              {
                'type': 'default_cards',
                'updated_at': 'x',
                'size': 1,
                'download_uri': 'https://data.scryfall.io/cards.json',
              },
            ],
          }),
          200,
        ),
      );
      final api = BulkApi(client, appVersion: 'test');
      expect(api.fetchTagsInfo(), throwsA(isA<StateError>()));
    });
  });
}
