import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:mymusicplayer/models/audio_track.dart';
import 'package:mymusicplayer/services/audio_player_service.dart';

import 'support/fake_player.dart';

const _tracks = [
  AudioTrack(id: 1, title: 'one', filePath: '/1'),
  AudioTrack(id: 2, title: 'two', filePath: '/2'),
  AudioTrack(id: 3, title: 'three', filePath: '/3'),
];

void main() {
  late FakePlayer player;
  late AudioPlayerService service;

  setUp(() {
    player = FakePlayer();
    service = AudioPlayerService(player: player)..setPlaylist(_tracks);
  });

  test('rapid skips end on the last requested track, playing', () async {
    player.holdLoads = true;
    final first = service.playAt(0);
    final second = service.next();
    final third = service.next();
    player.finishLoads();
    await Future.wait([first, second, third]);

    expect(service.currentIndex.value, 2);
    expect(service.currentTrack?.title, 'three');
    expect(service.isLoading.value, isFalse);
    expect(player.playing, isTrue);
  });

  test('removing the current track stops playback', () async {
    await service.playAt(1);

    service.setPlaylist([_tracks[0], _tracks[2]]);
    await Future<void>.delayed(Duration.zero);

    expect(service.currentTrack, isNull);
    expect(service.track.value, isNull);
    expect(player.playing, isFalse);
  });

  test('removing another track leaves the current one playing', () async {
    await service.playAt(1);

    service.setPlaylist([_tracks[1], _tracks[2]]);

    expect(service.currentTrack?.id, 2);
    expect(player.playing, isTrue);
    expect(player.loaded, ['/2']);
  });

  test('reloads the current track when its file moves', () async {
    await service.playAt(1);
    player.position = const Duration(seconds: 30);

    service.setPlaylist([
      _tracks[0],
      const AudioTrack(id: 2, title: 'two', filePath: '/moved'),
    ]);
    await Future<void>.delayed(Duration.zero);

    expect(player.loaded.last, '/moved');
    expect(player.seeks.last, const Duration(seconds: 30));
    expect(player.playing, isTrue);
  });

  test('skips a missing file in the direction of travel', () async {
    player.missing.add('/2');
    await service.playAt(0);

    await service.next();
    expect(service.currentIndex.value, 2);

    await service.previous();
    expect(service.currentIndex.value, 0);
    expect(player.playing, isTrue);
  });

  test('stops when no file can be played, and can retry', () async {
    player.missing.addAll(['/1', '/2', '/3']);
    await service.playAt(0);

    expect(player.loaded, ['/1', '/2', '/3']);
    expect(player.playing, isFalse);
    expect(service.isLoading.value, isFalse);

    player.missing.clear();
    await service.togglePlayPause();
    expect(player.playing, isTrue);
  });

  test('a pause while loading is respected', () async {
    player.holdLoads = true;
    final load = service.playAt(0);
    await service.togglePlayPause();
    player.finishLoads();
    await load;

    expect(player.playing, isFalse);

    await service.play();
    expect(player.playing, isTrue);
    expect(player.loaded, ['/1']);
  });

  test('a completion that arrives while loading does not skip', () async {
    player.holdLoads = true;
    final load = service.playAt(0);
    player.emit(ProcessingState.completed);
    player.finishLoads();
    await load;

    expect(service.currentIndex.value, 0);
  });

  test('previous restarts the track after three seconds', () async {
    await service.playAt(1);
    player.position = const Duration(seconds: 4);
    await service.previous();

    expect(player.seeks, [Duration.zero]);
    expect(service.currentIndex.value, 1);
  });

  test('previous does not use the old position while loading', () async {
    await service.playAt(2);
    player.position = const Duration(seconds: 40);
    player.holdLoads = true;
    final skip = service.next();
    final back = service.previous();
    player.finishLoads();
    await Future.wait([skip, back]);

    expect(player.seeks, isEmpty);
    expect(service.currentIndex.value, 2);
  });

  test('play starts the first track when nothing was chosen', () async {
    await service.play();

    expect(player.loaded, ['/1']);
    expect(player.playing, isTrue);
  });
}
