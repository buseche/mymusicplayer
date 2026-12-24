import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:mymusicplayer/models/audio_track.dart';
import 'package:mymusicplayer/services/audio_player_service.dart';

class _FakePlayer extends Fake implements AudioPlayer {
  final states = StreamController<ProcessingState>.broadcast(sync: true);
  final loaded = <String>[];

  @override
  Stream<ProcessingState> get processingStateStream => states.stream;

  @override
  Future<Duration?> setFilePath(
    String filePath, {
    Duration? initialPosition,
    bool preload = true,
    dynamic tag,
  }) async {
    loaded.add(filePath);
    return null;
  }

  @override
  Future<void> play() async {}
}

void main() {
  late _FakePlayer player;
  late AudioPlayerService service;

  setUp(() {
    player = _FakePlayer();
    service = AudioPlayerService(player: player)
      ..setPlaylist(const [
        AudioTrack(id: 1, title: 'one', filePath: '/one.mp3'),
        AudioTrack(id: 2, title: 'two', filePath: '/two.mp3'),
      ]);
  });

  Future<void> finishTrack() async {
    player.states.add(ProcessingState.completed);
    await pumpEventQueue();
  }

  test('plays the next track when the current one finishes', () async {
    await service.playAt(0);
    await finishTrack();

    expect(player.loaded, ['/one.mp3', '/two.mp3']);
    expect(service.currentIndex.value, 1);
  });

  test('starts over after the last track', () async {
    await service.playAt(1);
    await finishTrack();

    expect(service.currentIndex.value, 0);
  });

  test('ignores other processing states', () async {
    await service.playAt(0);
    player.states.add(ProcessingState.ready);
    await pumpEventQueue();

    expect(player.loaded, ['/one.mp3']);
  });
}
