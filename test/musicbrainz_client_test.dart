import 'dart:async';
import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mymusicplayer/services/musicbrainz_client.dart';

import 'support/musicbrainz_fixtures.dart';

void main() {
  late List<http.Request> requests;
  late List<Duration> waits;
  late DateTime now;

  MusicBrainzClient client(
    Future<http.Response> Function(http.Request) respond,
  ) {
    requests = [];
    waits = [];
    now = DateTime(2000);
    return MusicBrainzClient(
      client: MockClient((request) {
        requests.add(request);
        return respond(request);
      }),
      clock: () => now,
      wait: (duration) async {
        waits.add(duration);
        now = now.add(duration);
      },
    );
  }

  test('searches over HTTPS identifying the app and nobody else', () async {
    final api = client((_) async => jsonResponse(searchJson()));

    final results = await api.searchReleases(artist: 'Ana', album: 'Uno "x"');

    final request = requests.single;
    expect(request.url.scheme, 'https');
    expect(request.url.host, 'musicbrainz.org');
    expect(request.url.path, '/ws/2/release');
    expect(
      request.url.queryParameters['query'],
      r'release:"Uno \"x\"" AND artist:"Ana"',
    );
    expect(request.headers['User-Agent'], 'MyMusicPlayer/1.0 (personal app)');
    expect(results.single.id, 'r1');
    expect(results.single.title, 'Uno');
    expect(results.single.artist, 'Ana');
    expect(results.single.trackCount, 2);
    expect(results.single.isSpecial, isFalse);
  });

  test('retries with the first collaborator, then without artist', () async {
    final api = client((_) async => jsonResponse({'releases': []}));

    expect(await api.searchReleases(artist: 'Ana/Beto', album: 'Uno'), isEmpty);

    expect(requests.map((r) => r.url.queryParameters['query']), [
      'release:"Uno" AND artist:"Ana/Beto"',
      'release:"Uno" AND artist:"Ana"',
      'release:"Uno"',
    ]);
  });

  test('keeps at least one second between requests', () async {
    final api = client((_) async => jsonResponse(releaseJson()));

    await Future.wait([api.fetchRelease('r1'), api.fetchRelease('r1')]);

    expect(waits.single, greaterThanOrEqualTo(const Duration(seconds: 1)));
  });

  test('reads discs, positions, lengths and the original year', () async {
    final api = client((_) async => jsonResponse(releaseJson()));

    final release = await api.fetchRelease('r1');

    expect(release.title, 'Uno');
    expect(release.year, 1999);
    expect(release.tracks.map((t) => (t.disc, t.number, t.title)), [
      (1, 1, 'Primera'),
      (2, 1, 'Segunda'),
    ]);
    expect(release.tracks.first.durationMs, 1000);
    expect(release.tracks.last.durationMs, isNull);
    expect(requests.single.url.path, '/ws/2/release/r1');
  });

  test('waits and retries when the server is busy', () async {
    var calls = 0;
    final api = client(
      (_) async => ++calls == 1
          ? http.Response('', 503, headers: {'retry-after': '3'})
          : jsonResponse(releaseJson()),
    );

    await api.fetchRelease('r1');

    expect(calls, 2);
    expect(waits, contains(const Duration(seconds: 3)));
  });

  Future<void> expectMessage(
    Future<http.Response> Function(http.Request) respond,
    String fragment,
  ) => expectLater(
    client(respond).fetchRelease('r1'),
    throwsA(
      isA<MusicBrainzException>().having(
        (e) => e.message,
        'message',
        contains(fragment),
      ),
    ),
  );

  test('explains failures in Spanish', () async {
    await expectMessage((_) async => http.Response('', 503), 'ocupado');
    await expectMessage((_) async => http.Response('', 404), 'No se encontró');
    await expectMessage((_) async => http.Response('', 500), '500');
    await expectMessage(
      (_) async => throw http.ClientException('offline'),
      'conexión',
    );
    await expectMessage((_) async => throw TimeoutException('slow'), 'tardó');
    await expectMessage(
      (_) async => http.Response(jsonEncode([1]), 200),
      'inesperada',
    );
  });
}
