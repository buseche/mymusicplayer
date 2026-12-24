import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:mymusicplayer/models/audio_track.dart';
import 'package:mymusicplayer/screens/home_screen.dart';
import 'package:mymusicplayer/services/audio_player_service.dart';
import 'package:sqflite/sqflite.dart';

class _FakeAudioService extends Fake implements AudioPlayerService {
  @override
  final ValueNotifier<int?> currentIndex = ValueNotifier<int?>(null);

  @override
  final ValueNotifier<AudioTrack?> track = ValueNotifier<AudioTrack?>(null);

  @override
  Stream<PlayerState> get playerStateStream => const Stream.empty();

  @override
  AudioTrack? get currentTrack => null;

  @override
  void setPlaylist(List<AudioTrack> tracks) {}

  @override
  Future<void> previous() async {}

  @override
  Future<void> next() async {}

  @override
  Future<void> togglePlayPause() async {}
}

void main() {
  testWidgets('player bar stays above the system navigation bar', (
    tester,
  ) async {
    databaseFactory = databaseFactorySqflitePlugin;
    tester.binding.defaultBinaryMessenger.setMockMethodCallHandler(
      const MethodChannel('com.tekartik.sqflite'),
      (call) async => switch (call.method) {
        'getDatabasesPath' => '/tmp',
        'openDatabase' => 1,
        'query' =>
          '${call.arguments}'.contains('user_version')
              ? [
                  {'user_version': 1},
                ]
              : <Map<String, Object?>>[],
        _ => null,
      },
    );
    tester.view.devicePixelRatio = 1;
    tester.view.physicalSize = const Size(400, 800);
    tester.view.padding = const FakeViewPadding(bottom: 48);
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MaterialApp(home: HomeScreen(audioService: _FakeAudioService())),
    );
    await tester.pumpAndSettle();

    final button = tester.getRect(find.byIcon(Icons.play_circle));
    expect(button.bottom, lessThanOrEqualTo(800 - 48));
  });
}
