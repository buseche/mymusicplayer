import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:mymusicplayer/models/audio_track.dart';
import 'package:mymusicplayer/screens/home_screen.dart';
import 'package:mymusicplayer/screens/now_playing_screen.dart';
import 'package:mymusicplayer/services/audio_player_service.dart';
import 'package:mymusicplayer/services/library_service.dart';

import 'support/fake_player.dart';

class _FakeLibrary extends Fake implements LibraryService {
  _FakeLibrary(this.tracks);

  final List<AudioTrack> tracks;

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
    title: 'Primera',
    artist: 'Ana',
    album: 'Uno',
    filePath: '/1',
    durationMs: 200000,
  ),
  AudioTrack(
    id: 2,
    title: 'Segunda',
    artist: 'Beto',
    album: 'Dos',
    filePath: '/2',
    durationMs: 3725000,
  ),
];

void main() {
  late FakePlayer player;
  late AudioPlayerService service;

  final screen = find.byType(NowPlayingScreen);
  Finder inScreen(Finder matching) =>
      find.descendant(of: screen, matching: matching);
  Finder shown(String text) => inScreen(find.text(text));
  Finder control(IconData icon) => inScreen(find.byIcon(icon));
  Slider slider(WidgetTester tester) =>
      tester.widget<Slider>(inScreen(find.byType(Slider)));

  Future<void> show(
    WidgetTester tester, {
    List<AudioTrack> tracks = _tracks,
  }) async {
    player = FakePlayer();
    service = AudioPlayerService(player: player);
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(audioService: service, library: _FakeLibrary(tracks)),
      ),
    );
    await tester.pumpAndSettle();
  }

  Future<void> tap(WidgetTester tester, Finder finder) async {
    await tester.tap(finder);
    await tester.pumpAndSettle();
  }

  // The bar title is the last match: the list row with the same text is first.
  Future<void> tapBar(WidgetTester tester, String title) =>
      tap(tester, find.text(title).last);

  // The fake cannot load from inside its own completion event.
  void completeTrack() {
    player.holdLoads = true;
    player.emit(ProcessingState.completed);
    player.finishLoads();
  }

  Future<void> open(WidgetTester tester) async {
    await show(tester);
    await tap(tester, find.widgetWithText(ListTile, 'Primera'));
    await tapBar(tester, 'Primera');
  }

  void useView(WidgetTester tester, Size size, {FakeViewPadding? padding}) {
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = size;
    if (padding != null) tester.view.padding = padding;
    addTearDown(tester.view.reset);
  }

  testWidgets('tapping the bar opens the track with its cover', (tester) async {
    useView(tester, const Size(400, 800));
    await open(tester);

    expect(shown('Primera'), findsOneWidget);
    expect(shown('Ana'), findsOneWidget);
    expect(shown('Uno'), findsOneWidget);
    expect(control(Icons.music_note), findsOneWidget);
    expect(
      tester.getCenter(control(Icons.music_note)).dx,
      tester.getCenter(screen).dx,
    );
  });

  testWidgets('tapping the bar with nothing playing does nothing', (
    tester,
  ) async {
    await show(tester);
    await tap(tester, find.text('Sin reproducción'));

    expect(screen, findsNothing);
  });

  testWidgets('the bar buttons do not open the view', (tester) async {
    await show(tester);
    await tap(tester, find.widgetWithText(ListTile, 'Primera'));
    await tap(tester, find.byIcon(Icons.skip_next));
    await tap(tester, find.byIcon(Icons.pause_circle));
    await tap(tester, find.byIcon(Icons.skip_previous));

    expect(screen, findsNothing);
  });

  testWidgets('controls drive the player', (tester) async {
    await open(tester);

    await tap(tester, control(Icons.skip_next));
    expect(shown('Segunda'), findsOneWidget);
    await tap(tester, control(Icons.skip_previous));
    expect(shown('Primera'), findsOneWidget);
    await tap(tester, control(Icons.pause_circle));
    expect(player.playing, isFalse);
    await tap(tester, control(Icons.play_circle));
    expect(player.playing, isTrue);
  });

  testWidgets('follows auto-advance and outside controls', (tester) async {
    await open(tester);

    completeTrack();
    await tester.pumpAndSettle();
    expect(shown('Segunda'), findsOneWidget);
    expect(shown('Beto'), findsOneWidget);
    expect(shown('1:02:05'), findsOneWidget);

    await service.pause();
    await tester.pumpAndSettle();
    expect(control(Icons.play_circle), findsOneWidget);
  });

  testWidgets('shows elapsed and total time', (tester) async {
    await open(tester);
    expect(shown('0:00'), findsOneWidget);
    expect(shown('3:20'), findsOneWidget);

    player.advanceTo(const Duration(seconds: 65));
    await tester.pump();

    expect(shown('1:05'), findsOneWidget);
    expect(slider(tester).value, 65000);
  });

  testWidgets('dragging the seek bar ignores updates and seeks once', (
    tester,
  ) async {
    await open(tester);
    final gesture = await tester.startGesture(
      tester.getCenter(inScreen(find.byType(Slider))),
    );
    await gesture.moveBy(const Offset(40, 0));
    await gesture.moveBy(const Offset(40, 0));
    await tester.pump();
    final dragged = slider(tester).value;

    player.advanceTo(const Duration(seconds: 5));
    await tester.pump();
    expect(slider(tester).value, dragged);
    expect(player.seeks, isEmpty);

    await gesture.up();
    await tester.pumpAndSettle();
    expect(player.seeks, [Duration(milliseconds: dragged.round())]);
    expect(slider(tester).value, dragged.roundToDouble());
  });

  testWidgets('a track change during a drag does not seek the new one', (
    tester,
  ) async {
    await open(tester);
    final gesture = await tester.startGesture(
      tester.getCenter(inScreen(find.byType(Slider))),
    );
    await gesture.moveBy(const Offset(60, 0));
    await tester.pump();

    completeTrack();
    await tester.pump();
    await gesture.up();
    await tester.pumpAndSettle();

    expect(player.seeks, isEmpty);
    expect(slider(tester).value, 0);
  });

  testWidgets('swiping down from the seek bar closes without seeking', (
    tester,
  ) async {
    await open(tester);
    final gesture = await tester.startGesture(
      tester.getCenter(inScreen(find.byType(Slider))),
    );
    // Long enough for the slider to treat the press as a possible tap.
    await tester.pump(const Duration(milliseconds: 200));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(const Offset(0, 30));
      await tester.pump(const Duration(milliseconds: 50));
    }
    await gesture.up();
    await tester.pumpAndSettle();

    expect(player.seeks, isEmpty);
    expect(screen, findsNothing);
  });

  testWidgets('the view slides up when opening', (tester) async {
    await show(tester);
    await tap(tester, find.widgetWithText(ListTile, 'Primera'));
    await tester.tap(find.text('Primera').last);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.getTopLeft(screen).dy, greaterThan(0));
    await tester.pumpAndSettle();
    expect(tester.getTopLeft(screen).dy, 0);
  });

  // Slow on purpose, so that only the distance decides.
  Future<TestGesture> dragView(WidgetTester tester, double dy) async {
    final gesture = await tester.startGesture(tester.getCenter(screen));
    for (var i = 0; i < 10; i++) {
      await gesture.moveBy(Offset(0, dy / 10));
      await tester.pump(const Duration(milliseconds: 100));
    }
    return gesture;
  }

  testWidgets('a long drag follows the finger and closes', (tester) async {
    await open(tester);
    final gesture = await dragView(tester, 300);

    expect(tester.getTopLeft(screen).dy, closeTo(300, 40));
    expect(find.byType(TabBar), findsOneWidget);
    await gesture.up();
    await tester.pumpAndSettle();
    expect(screen, findsNothing);
  });

  testWidgets('a short or upward drag snaps back', (tester) async {
    await open(tester);

    for (final dy in [80.0, -200.0]) {
      final gesture = await dragView(tester, dy);
      await gesture.up();
      await tester.pumpAndSettle();
      expect(tester.getTopLeft(screen).dy, 0);
    }
  });

  testWidgets('a quick flick down closes', (tester) async {
    await open(tester);
    await tester.fling(screen, const Offset(0, 100), 1500);
    await tester.pumpAndSettle();

    expect(screen, findsNothing);
  });

  testWidgets('dragging all the way down still closes cleanly', (tester) async {
    await open(tester);
    final gesture = await dragView(tester, 900);
    await gesture.up();
    await tester.pumpAndSettle();

    expect(screen, findsNothing);
    await tap(tester, find.text('Artistas'));
    expect(find.text('Beto'), findsOneWidget);
  });

  testWidgets('the chevron and the system back close it', (tester) async {
    await open(tester);
    await tap(tester, control(Icons.keyboard_arrow_down));
    expect(screen, findsNothing);

    await tapBar(tester, 'Primera');
    await tester.binding.handlePopRoute();
    await tester.pumpAndSettle();
    expect(screen, findsNothing);
  });

  testWidgets('closing returns to the artist page it came from', (
    tester,
  ) async {
    await show(tester);
    await tap(tester, find.text('Artistas'));
    await tap(tester, find.text('Ana'));
    await tap(tester, find.widgetWithText(ListTile, 'Primera'));
    await tapBar(tester, 'Primera');

    await tap(tester, control(Icons.keyboard_arrow_down));
    expect(find.widgetWithText(AppBar, 'Ana'), findsOneWidget);

    await tester.pageBack();
    await tester.pumpAndSettle();
    expect(find.text('Beto'), findsOneWidget);
  });

  testWidgets('closing keeps the list scroll position', (tester) async {
    await show(
      tester,
      tracks: [
        for (var i = 10; i < 60; i++)
          AudioTrack(id: i, title: 'tema $i', filePath: '/$i'),
      ],
    );
    await tester.drag(find.text('tema 12'), const Offset(0, -600));
    await tester.pumpAndSettle();
    final y = tester.getTopLeft(find.text('tema 22')).dy;
    await tap(tester, find.text('tema 22'));
    await tapBar(tester, 'tema 22');
    final gesture = await dragView(tester, 400);
    await gesture.up();
    await tester.pumpAndSettle();

    expect(tester.getTopLeft(find.text('tema 22').first).dy, y);
  });

  const insets = FakeViewPadding(top: 32, bottom: 48);
  for (final (name, size, scale) in [
    ('portrait', const Size(400, 800), 1.0),
    ('small', const Size(320, 480), 1.0),
    ('small with large text', const Size(320, 480), 2.0),
    ('landscape', const Size(640, 320), 1.0),
  ]) {
    testWidgets('fits inside the system bars: $name', (tester) async {
      useView(tester, size, padding: insets);
      tester.platformDispatcher.textScaleFactorTestValue = scale;
      addTearDown(tester.platformDispatcher.clearTextScaleFactorTestValue);
      await open(tester);

      expect(tester.takeException(), isNull);
      expect(
        tester.getRect(control(Icons.keyboard_arrow_down)).top,
        greaterThanOrEqualTo(32),
      );
      final bottom = size.height - 48;
      for (final icon in [
        Icons.skip_previous,
        Icons.pause_circle,
        Icons.skip_next,
      ]) {
        expect(tester.getRect(control(icon)).bottom, lessThanOrEqualTo(bottom));
      }
      expect(control(Icons.music_note).hitTestable(), findsOneWidget);
    });
  }
}
