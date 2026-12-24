import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mymusicplayer/models/audio_track.dart';
import 'package:mymusicplayer/screens/artist_screen.dart';
import 'package:mymusicplayer/screens/home_screen.dart';
import 'package:mymusicplayer/screens/now_playing_screen.dart';
import 'package:mymusicplayer/screens/search_screen.dart';
import 'package:mymusicplayer/services/audio_player_service.dart';
import 'package:mymusicplayer/services/library_service.dart';
import 'package:mymusicplayer/services/musicbrainz_client.dart';
import 'package:mymusicplayer/services/tag_editor.dart';
import 'package:mymusicplayer/widgets/player_bar.dart';

import 'support/fake_player.dart';

class _FakeLibrary extends Fake implements LibraryService {
  _FakeLibrary(this.tracks);

  List<AudioTrack> tracks;

  @override
  Future<List<AudioTrack>> getTracks() async => tracks;

  @override
  Future<void> syncWithDevice({ProgressCallback? onProgress}) async {}

  @override
  Future<void> upgradePendingTracks({ProgressCallback? onProgress}) async {}
}

const _tracks = [
  AudioTrack(
    id: 1,
    title: 'Canción uno',
    artist: 'Ana',
    album: 'Primero',
    year: 2001,
    filePath: '/1',
  ),
  AudioTrack(id: 2, title: 'Ajena', artist: 'Beto', filePath: '/2'),
  AudioTrack(
    id: 3,
    title: 'Final',
    artist: 'Ana',
    album: 'Segundo',
    year: 2002,
    filePath: '/3',
  ),
];

void main() {
  late AudioPlayerService service;

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Future<void> type(WidgetTester tester, String query) async {
    await tester.enterText(find.byType(TextField), query);
    await tester.pumpAndSettle();
  }

  Future<void> openSearch(
    WidgetTester tester, [
    List<AudioTrack> tracks = _tracks,
  ]) async {
    service = AudioPlayerService(player: FakePlayer());
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(audioService: service, library: _FakeLibrary(tracks)),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, find.byTooltip('Buscar'));
  }

  Finder inSearch(Finder finder) =>
      find.descendant(of: find.byType(SearchScreen), matching: finder);

  Finder tile(String title) => inSearch(find.widgetWithText(ListTile, title));

  testWidgets('opens focused, with a hint and a clear button', (tester) async {
    await openSearch(tester);

    expect(tester.testTextInput.isVisible, isTrue);
    expect(find.text('Busca canciones, artistas o álbumes.'), findsOneWidget);
    expect(find.byTooltip('Borrar búsqueda'), findsNothing);

    await type(tester, 'zzz');
    expect(find.text('No hay resultados para "zzz".'), findsOneWidget);

    await tap(tester, find.byTooltip('Borrar búsqueda'));
    expect(find.text('zzz'), findsNothing);
    expect(find.text('Busca canciones, artistas o álbumes.'), findsOneWidget);
  });

  testWidgets('groups results under headings', (tester) async {
    await openSearch(tester);
    await type(tester, 'n');

    for (final heading in ['Canciones', 'Artistas', 'Álbumes']) {
      expect(inSearch(find.text(heading)), findsOneWidget);
    }

    await type(tester, 'beto');
    expect(inSearch(find.text('Artistas')), findsOneWidget);
    expect(inSearch(find.text('Álbumes')), findsNothing);
  });

  testWidgets('a song queues the whole library and is highlighted', (
    tester,
  ) async {
    await openSearch(tester);
    await type(tester, 'cancion');
    await tap(tester, tile('Canción uno'));

    expect(service.currentTrack?.title, 'Canción uno');
    final title = tester.widget<Text>(
      find.descendant(
        of: tile('Canción uno'),
        matching: find.text('Canción uno'),
      ),
    );
    expect(title.style?.fontWeight, FontWeight.bold);

    await tap(tester, inSearch(find.byIcon(Icons.skip_next)));
    expect(service.currentTrack?.title, 'Ajena');
  });

  testWidgets('an artist result opens the artist page', (tester) async {
    await openSearch(tester);
    await type(tester, 'beto');
    await tap(tester, tile('Beto').last);

    expect(find.byType(ArtistScreen), findsOneWidget);
    expect(find.widgetWithText(AppBar, 'Beto'), findsOneWidget);
  });

  testWidgets('an album result opens its artist scrolled to the album', (
    tester,
  ) async {
    await openSearch(tester, [
      for (var i = 0; i < 30; i++)
        AudioTrack(
          id: i + 10,
          title: 'tema $i',
          artist: 'Ana',
          album: 'Viejo',
          year: 1990,
          trackNumber: i + 1,
          filePath: '/$i',
        ),
      for (var i = 0; i < 20; i++)
        AudioTrack(
          id: i + 100,
          title: 'nuevo $i',
          artist: 'Ana',
          album: 'Reciente',
          year: 2000,
          trackNumber: i + 1,
          filePath: '/n$i',
        ),
    ]);
    await type(tester, 'reciente');
    await tester.scrollUntilVisible(
      tile('Reciente'),
      300,
      scrollable: find.descendant(
        of: inSearch(find.byType(ListView)),
        matching: find.byType(Scrollable),
      ),
    );
    await tester.pumpAndSettle();
    await tap(tester, tile('Reciente'));

    final header = find.descendant(
      of: find.byType(ArtistScreen),
      matching: find.text('Reciente'),
    );
    final appBarBottom = tester.getBottomLeft(find.byType(AppBar).last).dy;
    expect(tester.getTopLeft(header).dy, greaterThanOrEqualTo(appBarBottom));
    expect(tester.getTopLeft(header).dy, lessThan(appBarBottom + 100));
  });

  testWidgets('results follow library changes', (tester) async {
    final tracks = ValueNotifier<List<AudioTrack>>(const []);
    final upgrading = ValueNotifier(false);
    service = AudioPlayerService(player: FakePlayer());
    await tester.pumpWidget(
      MaterialApp(
        home: SearchScreen(
          audioService: service,
          tracks: tracks,
          upgrading: upgrading,
          tagEditor: TagEditor(
            library: _FakeLibrary(const []),
            musicBrainz: MusicBrainzClient.shared,
            onChanged: () async {},
          ),
        ),
      ),
    );
    expect(find.text('No hay audios indexados aún.'), findsOneWidget);

    await type(tester, 'ajena');
    tracks.value = _tracks;
    await tester.pumpAndSettle();

    expect(tile('Ajena'), findsOneWidget);
  });

  testWidgets('player bar stays above navigation bar and keyboard', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 700);
    tester.view.padding = const FakeViewPadding(bottom: 48);
    addTearDown(tester.view.reset);
    await openSearch(tester);
    await type(tester, 'n');
    Rect button() => tester.getRect(inSearch(find.byIcon(Icons.play_circle)));

    expect(button().bottom, lessThanOrEqualTo(700 - 48));

    tester.view.padding = FakeViewPadding.zero;
    tester.view.viewInsets = const FakeViewPadding(bottom: 320);
    await tester.pumpAndSettle();

    expect(button().bottom, lessThanOrEqualTo(700 - 320));
    expect(button().bottom, greaterThan(700 - 320 - 40));
    expect(tester.takeException(), isNull);
  });

  testWidgets('player bar opens now playing and drops the keyboard', (
    tester,
  ) async {
    await openSearch(tester);
    await type(tester, 'ajena');
    await tap(tester, tile('Ajena'));
    await tap(tester, find.byType(TextField));
    await tap(tester, inSearch(find.byType(PlayerBar)));

    expect(find.byType(NowPlayingScreen), findsOneWidget);
    expect(tester.testTextInput.isVisible, isFalse);
  });
}
