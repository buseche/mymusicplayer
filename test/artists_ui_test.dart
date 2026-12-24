import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mymusicplayer/models/audio_track.dart';
import 'package:mymusicplayer/screens/home_screen.dart';
import 'package:mymusicplayer/models/picked_audio.dart';
import 'package:mymusicplayer/services/audio_player_service.dart';
import 'package:mymusicplayer/services/device_media.dart';
import 'package:mymusicplayer/services/library_service.dart';
import 'package:mymusicplayer/widgets/track_tile.dart';

import 'support/fake_media.dart';
import 'support/fake_player.dart';

class _FakeLibrary extends Fake implements LibraryService {
  _FakeLibrary(this.tracks);

  List<AudioTrack> tracks;
  List<AudioTrack> incoming = [];
  final importing = Completer<void>();

  @override
  Future<List<AudioTrack>> getTracks() async => tracks;

  @override
  Future<void> syncWithDevice({ProgressCallback? onProgress}) async {}

  @override
  Future<void> upgradePendingTracks({ProgressCallback? onProgress}) async {}

  @override
  Future<ImportResult> importFiles(
    List<PickedAudioCandidate> candidates, {
    ProgressCallback? onProgress,
  }) async {
    await importing.future;
    tracks = [...incoming, ...tracks];
    return ImportResult(added: incoming.length);
  }
}

const _tracks = [
  AudioTrack(
    id: 1,
    title: 'Segunda',
    artist: 'Ana',
    album: 'Uno',
    year: 2001,
    trackNumber: 2,
    filePath: '/1',
  ),
  AudioTrack(id: 2, title: 'Ajena', artist: 'Beto', filePath: '/2'),
  AudioTrack(
    id: 3,
    title: 'Primera',
    artist: 'Ana',
    album: 'Uno',
    trackNumber: 1,
    filePath: '/3',
  ),
  AudioTrack(id: 4, title: 'Suelta', filePath: '/4'),
];

void main() {
  late FakePlayer player;
  late AudioPlayerService service;
  late _FakeLibrary library;

  Future<void> show(WidgetTester tester, [List<AudioTrack>? tracks]) async {
    player = FakePlayer();
    service = AudioPlayerService(player: player);
    library = _FakeLibrary(tracks ?? _tracks);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          audioService: service,
          library: library,
          media: FakeMedia()
            ..files = const [
              DeviceAudio(path: '/s/Music/x.mp3', size: 1, isMusic: true),
            ],
        ),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> openArtists(WidgetTester tester) async {
    await tester.tap(find.text('Artistas'));
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  Finder tile(String title) => find.widgetWithText(ListTile, title);

  bool isBold(WidgetTester tester, String title) =>
      tester
          .widget<Text>(
            find.descendant(of: tile(title), matching: find.text(title)),
          )
          .style
          ?.fontWeight ==
      FontWeight.bold;

  testWidgets('indexes artists with sections and counts', (tester) async {
    await show(tester);
    await openArtists(tester);

    expect(find.text('A'), findsOneWidget);
    expect(find.text('B'), findsOneWidget);
    expect(find.text('1 álbum · 2 canciones'), findsOneWidget);
    expect(find.text('1 canción'), findsNWidgets(2));
    expect(
      tester.getTopLeft(find.text('Artista desconocido')).dy,
      greaterThan(tester.getTopLeft(find.text('Beto')).dy),
    );
  });

  testWidgets('artist page queues that artist and back returns', (
    tester,
  ) async {
    await show(tester);
    await openArtists(tester);
    await tap(tester, find.text('Ana'));

    expect(find.text('Uno'), findsOneWidget);
    expect(find.text('2001'), findsOneWidget);
    expect(
      tester.getTopLeft(find.text('Primera')).dy,
      lessThan(tester.getTopLeft(find.text('Segunda')).dy),
    );

    await tap(tester, tile('Segunda'));
    expect(service.currentTrack?.title, 'Segunda');
    expect(isBold(tester, 'Segunda'), isTrue);
    expect(isBold(tester, 'Primera'), isFalse);

    await tap(tester, find.byIcon(Icons.skip_next));
    expect(service.currentTrack?.title, 'Primera');
    expect(isBold(tester, 'Primera'), isTrue);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('1 álbum · 2 canciones'), findsOneWidget);

    await tap(tester, find.text('Canciones'));
    final highlighted = tester
        .widgetList<TrackTile>(find.byType(TrackTile))
        .where((t) => t.isCurrent);
    expect([for (final t in highlighted) t.track.title], ['Primera']);

    await tap(tester, tile('Segunda'));
    await tap(tester, find.byIcon(Icons.skip_next));
    expect(service.currentTrack?.title, 'Ajena');
  });

  testWidgets('an import updates the artist page and keeps its queue', (
    tester,
  ) async {
    await show(tester);
    library.incoming = const [
      AudioTrack(
        id: 9,
        title: 'Tercera',
        artist: 'Ana',
        album: 'Uno',
        trackNumber: 3,
        filePath: '/9',
      ),
    ];
    // The indeterminate progress bar never settles, so frames are pumped.
    Future<void> tapWhileImporting(Finder finder) async {
      await tester.tap(finder);
      await tester.pump();
      await tester.pump(const Duration(seconds: 1));
      await tester.pump();
    }

    await tap(tester, find.byIcon(Icons.add));
    await tap(tester, find.text('Music'));
    await tapWhileImporting(find.byType(FilledButton));
    await tapWhileImporting(find.text('Artistas'));
    await tapWhileImporting(find.text('Ana'));
    await tapWhileImporting(tile('Segunda'));

    library.importing.complete();
    await tester.pumpAndSettle();

    expect(find.text('Tercera'), findsOneWidget);
    await tap(tester, find.byIcon(Icons.skip_next));
    expect(service.currentTrack?.title, 'Tercera');
    await tap(tester, find.byIcon(Icons.skip_next));
    expect(service.currentTrack?.title, 'Primera');
  });

  testWidgets('player bar stays above the navigation bar everywhere', (
    tester,
  ) async {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    tester.view.padding = const FakeViewPadding(bottom: 48);
    addTearDown(tester.view.reset);
    void expectAboveNavigationBar() => expect(
      tester.getRect(find.byIcon(Icons.play_circle)).bottom,
      lessThanOrEqualTo(800 - 48),
    );

    await show(tester);
    expectAboveNavigationBar();
    await openArtists(tester);
    expectAboveNavigationBar();
    await tap(tester, find.text('Ana'));
    expectAboveNavigationBar();
  });

  testWidgets('switching tabs keeps each scroll position', (tester) async {
    await show(tester, [
      for (var i = 10; i < 60; i++)
        AudioTrack(id: i, title: 'tema $i', artist: 'art $i', filePath: '/$i'),
    ]);

    await tester.drag(find.text('tema 12'), const Offset(0, -600));
    await tester.pumpAndSettle();
    final songY = tester.getTopLeft(find.text('tema 22')).dy;

    await openArtists(tester);
    await tester.drag(find.text('art 12'), const Offset(0, -900));
    await tester.pumpAndSettle();
    final artistY = tester.getTopLeft(find.text('art 27')).dy;

    await tap(tester, find.text('Canciones'));
    expect(tester.getTopLeft(find.text('tema 22')).dy, songY);
    await openArtists(tester);
    expect(tester.getTopLeft(find.text('art 27')).dy, artistY);
  });
}
