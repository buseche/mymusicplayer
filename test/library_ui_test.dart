import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:mymusicplayer/models/audio_track.dart';
import 'package:mymusicplayer/screens/home_screen.dart';
import 'package:mymusicplayer/services/audio_player_service.dart';
import 'package:mymusicplayer/services/library_service.dart';

class _FakeAudioService extends Fake implements AudioPlayerService {
  @override
  final ValueNotifier<int?> currentIndex = ValueNotifier<int?>(null);
  @override
  final ValueNotifier<AudioTrack?> track = ValueNotifier<AudioTrack?>(null);
  List<AudioTrack> playlist = [];
  final played = <int>[];

  @override
  Stream<PlayerState> get playerStateStream => const Stream.empty();

  @override
  AudioTrack? get currentTrack =>
      currentIndex.value == null ? null : playlist[currentIndex.value!];

  @override
  void setPlaylist(List<AudioTrack> tracks) => playlist = [...tracks];

  @override
  Future<void> playQueue(
    int index, {
    QueueSelector select = wholeLibrary,
  }) async {
    played.add(index);
    currentIndex.value = index;
    track.value = select(playlist)[index];
  }
}

class _FakeLibrary extends Fake implements LibraryService {
  _FakeLibrary(this.tracks);

  final List<AudioTrack> tracks;
  final upgrade = Completer<void>();
  ProgressCallback? report;

  @override
  Future<List<AudioTrack>> getTracks() async => tracks;

  @override
  Future<void> syncWithDevice({ProgressCallback? onProgress}) async {}

  @override
  Future<void> upgradePendingTracks({ProgressCallback? onProgress}) {
    report = onProgress;
    return upgrade.future;
  }
}

const _tagged = AudioTrack(
  id: 1,
  title: 'Tema',
  filePath: '/1.mp3',
  artist: 'Ana',
  album: 'Uno',
  year: 2001,
);
const _bare = AudioTrack(id: 2, title: 'Audio', filePath: '/2.mp3');

void main() {
  Future<_FakeAudioService> show(
    WidgetTester tester,
    _FakeLibrary library,
  ) async {
    final audio = _FakeAudioService();
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(audioService: audio, library: library),
      ),
    );
    await tester.pump();
    return audio;
  }

  testWidgets('shows cover placeholder, subtitle and player info', (
    tester,
  ) async {
    final library = _FakeLibrary([_tagged, _bare])..upgrade.complete();
    await show(tester, library);
    await tester.pumpAndSettle();

    expect(find.text('Ana · Uno · 2001'), findsOneWidget);
    expect(find.byIcon(Icons.music_note), findsNWidgets(2));
    expect(
      tester.widget<ListTile>(find.byType(ListTile).last).subtitle,
      isNull,
    );

    await tester.tap(find.text('Tema'));
    await tester.pump();

    expect(find.byIcon(Icons.graphic_eq), findsOneWidget);
    expect(find.text('Tema'), findsNWidgets(2));
    expect(find.text('Ana'), findsOneWidget);
  });

  testWidgets('shows progress and blocks actions while upgrading', (
    tester,
  ) async {
    final library = _FakeLibrary([_tagged]);
    final audio = await show(tester, library);
    library.report!(1, 4);
    await tester.pump();

    final bar = tester.widget<LinearProgressIndicator>(
      find.byType(LinearProgressIndicator),
    );
    expect(bar.value, 0.25);
    expect(find.text('Actualizando biblioteca: 1 de 4'), findsOneWidget);
    expect(
      tester
          .widget<IconButton>(find.widgetWithIcon(IconButton, Icons.add))
          .onPressed,
      isNull,
    );
    await tester.tap(find.text('Tema'));
    expect(audio.played, isEmpty);
    expect(audio.playlist, isEmpty);

    library.upgrade.complete();
    await tester.pumpAndSettle();

    expect(find.byType(LinearProgressIndicator), findsNothing);
    expect(audio.playlist, hasLength(1));
  });

  testWidgets('a failing upgrade still shows the library', (tester) async {
    final library = _FakeLibrary([_tagged]);
    final audio = await show(tester, library);

    library.upgrade.completeError(StateError('boom'));
    await tester.pumpAndSettle();

    expect(find.text('Tema'), findsOneWidget);
    expect(audio.playlist, hasLength(1));
    expect(find.byType(LinearProgressIndicator), findsNothing);
  });
}
