import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:http/http.dart' as http;
import 'package:http/testing.dart';
import 'package:mymusicplayer/models/audio_track.dart';
import 'package:mymusicplayer/screens/home_screen.dart';
import 'package:mymusicplayer/services/audio_player_service.dart';
import 'package:mymusicplayer/services/library_service.dart';
import 'package:mymusicplayer/services/musicbrainz_client.dart';

import 'support/fake_player.dart';
import 'support/musicbrainz_fixtures.dart';

class _MemoryLibrary extends Fake implements LibraryService {
  _MemoryLibrary(this.tracks);

  List<AudioTrack> tracks;
  final applied = <Map<int, Map<String, Object?>>>[];
  final restored = <List<int>>[];

  @override
  Future<List<AudioTrack>> getTracks() async => tracks;

  @override
  Future<void> syncWithDevice({ProgressCallback? onProgress}) async {}

  @override
  Future<void> upgradePendingTracks({ProgressCallback? onProgress}) async {}

  @override
  Future<void> applyTags(Map<int, Map<String, Object?>> changes) async {
    applied.add(changes);
    tracks = [
      for (final t in tracks)
        if (changes[t.id] case final c?)
          AudioTrack(
            id: t.id,
            title: c['title'] as String,
            artist: c['artist'] as String?,
            album: c['album'] as String?,
            year: c['year'] as int?,
            trackNumber: c['track_number'] as int?,
            discNumber: c['disc_number'] as int?,
            durationMs: t.durationMs,
            filePath: t.filePath,
          )
        else
          t,
    ];
  }

  @override
  Future<int> restoreOriginalTags(List<AudioTrack> songs) async {
    restored.add([for (final song in songs) song.id]);
    return 0;
  }
}

const _tracks = [
  AudioTrack(
    id: 1,
    title: 'primera - remastered',
    artist: 'Ana',
    album: 'Uno (Deluxe Edition)',
    durationMs: 100000,
    filePath: '/1',
  ),
  AudioTrack(
    id: 2,
    title: 'segunda',
    artist: 'Ana',
    album: 'Uno (Deluxe Edition)',
    durationMs: 100000,
    filePath: '/2',
  ),
  AudioTrack(
    id: 3,
    title: 'Rareza',
    artist: 'Ana',
    album: 'Uno (Deluxe Edition)',
    filePath: '/3',
  ),
];

void main() {
  late _MemoryLibrary library;
  late AudioPlayerService service;
  late bool offline;

  http.Response respond(http.Request request) {
    if (request.url.path.endsWith('/release')) {
      return jsonResponse(searchJson(ids: ['r1', 'r2']));
    }
    final second = request.url.path.endsWith('r2');
    return jsonResponse(
      releaseJson(
        title: second ? 'Otra' : 'Uno',
        artist: 'The Ana',
        // The second song is too long to be sure about it.
        songs: const [('Primera', 101000), ('Segunda', 120000)],
      ),
    );
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> openArtist(WidgetTester tester) async {
    offline = false;
    library = _MemoryLibrary(_tracks);
    service = AudioPlayerService(player: FakePlayer());
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          audioService: service,
          library: library,
          musicBrainz: MusicBrainzClient(
            client: MockClient((request) async {
              if (offline) throw http.ClientException('offline');
              return respond(request);
            }),
            wait: (_) async {},
          ),
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, find.text('Artistas'));
    await tap(tester, find.text('Ana'));
  }

  Future<void> choose(WidgetTester tester, String action) async {
    await tap(tester, find.byTooltip('Opciones del álbum'));
    await tap(tester, find.text(action));
  }

  testWidgets('previews and applies only the confirmed changes', (
    tester,
  ) async {
    await openArtist(tester);
    await tap(tester, find.text('Rareza'));
    await tap(tester, find.widgetWithText(ListTile, 'primera - remastered'));
    await choose(tester, 'Corregir etiquetas');

    expect(find.text('primera - remastered → Primera'), findsOneWidget);
    expect(find.textContaining('Coincidencia dudosa'), findsOneWidget);
    expect(find.textContaining('Sin coincidencia'), findsOneWidget);
    expect(library.applied, isEmpty);

    await tap(tester, find.text('Aplicar (1)'));

    expect(library.applied.single.keys, [1]);
    expect(service.currentTrack?.title, 'Primera');
    // The queue keeps the song that moved to another artist.
    await service.next();
    await service.next();
    await service.next();
    expect(service.currentTrack?.title, 'Primera');
    expect(find.text('Rareza'), findsWidgets);
  });

  testWidgets('follows the album when the artist is renamed', (tester) async {
    await openArtist(tester);
    library.tracks = library.tracks.take(2).toList();
    await tester.pageBack();
    await tester.pumpAndSettle();
    await tap(tester, find.text('Ana'));
    await choose(tester, 'Corregir etiquetas');
    await tester.ensureVisible(find.textContaining('segunda → Segunda'));
    await tester.pumpAndSettle();
    await tap(tester, find.textContaining('segunda → Segunda'));
    await tap(tester, find.text('Aplicar (2)'));

    expect(find.widgetWithText(AppBar, 'The Ana'), findsOneWidget);
    expect(find.text('Primera'), findsOneWidget);
  });

  testWidgets('another release can be chosen', (tester) async {
    await openArtist(tester);
    await choose(tester, 'Corregir etiquetas');

    await tap(tester, find.text('Cambiar edición'));
    await tap(tester, find.textContaining('US'));

    expect(find.textContaining('Otra'), findsWidgets);
  });

  testWidgets('tells when there is no connection', (tester) async {
    await openArtist(tester);
    offline = true;
    await choose(tester, 'Corregir etiquetas');

    expect(find.textContaining('Sin conexión'), findsOneWidget);
    expect(library.applied, isEmpty);
  });

  testWidgets('restores after confirmation', (tester) async {
    await openArtist(tester);
    await choose(tester, 'Restaurar etiquetas originales');
    expect(library.restored, isEmpty);

    await tap(tester, find.text('Restaurar'));

    expect(library.restored.single, unorderedEquals([1, 2, 3]));
  });
}
