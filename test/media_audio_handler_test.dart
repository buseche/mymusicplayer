import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:mymusicplayer/models/audio_track.dart';
import 'package:mymusicplayer/services/audio_player_service.dart';
import 'package:mymusicplayer/services/media_audio_handler.dart';

import 'support/fake_player.dart';

void main() {
  late FakePlayer player;
  late AudioPlayerService service;
  late MediaAudioHandler handler;
  late File cover;

  setUp(() {
    final directory = Directory.systemTemp.createTempSync('handler');
    addTearDown(() => directory.deleteSync(recursive: true));
    cover = File('${directory.path}/cover.jpg')..writeAsBytesSync([1]);

    player = FakePlayer();
    service = AudioPlayerService(player: player);
    handler = MediaAudioHandler(service, metadataDelay: Duration.zero);
    service.setPlaylist([
      AudioTrack(
        id: 1,
        title: 'one',
        artist: 'Ana',
        album: 'Uno',
        durationMs: 9000,
        filePath: '/1',
        coverPath: cover.path,
      ),
      const AudioTrack(
        id: 2,
        title: 'two',
        filePath: '/2',
        coverPath: '/gone.jpg',
      ),
    ]);
  });

  Future<void> settle() =>
      Future<void>.delayed(const Duration(milliseconds: 5));

  PlaybackState state() => handler.playbackState.value;

  test('clears the notification when the track is removed', () async {
    await service.playAt(0);
    await settle();

    service.setPlaylist(const []);
    await settle();

    expect(handler.mediaItem.value, isNull);
    expect(state().processingState, AudioProcessingState.idle);
  });

  test('publishes nothing to control before a track is chosen', () async {
    await settle();

    expect(state().processingState, AudioProcessingState.idle);
    expect(handler.mediaItem.value, isNull);
  });

  test('mirrors playback started from the app', () async {
    await service.playAt(0);
    await settle();

    final item = handler.mediaItem.value!;
    expect(item.title, 'one');
    expect(item.artist, 'Ana');
    expect(item.album, 'Uno');
    expect(item.duration, const Duration(seconds: 9));
    expect(item.artUri, Uri.file(cover.path));
    expect(state().playing, isTrue);
    expect(state().processingState, AudioProcessingState.ready);
    expect(state().controls, [
      MediaControl.skipToPrevious,
      MediaControl.pause,
      MediaControl.skipToNext,
    ]);
    expect(state().androidCompactActionIndices, [0, 1, 2]);
    expect(state().systemActions, contains(MediaAction.seek));
  });

  test('notification buttons drive the player service', () async {
    await service.playAt(0);

    await handler.pause();
    await settle();
    expect(player.playing, isFalse);
    expect(state().controls, contains(MediaControl.play));
    expect(state().controls, contains(MediaControl.stop));

    await handler.play();
    await handler.skipToNext();
    await settle();
    expect(service.currentIndex.value, 1);
    expect(handler.mediaItem.value!.title, 'two');
    expect(handler.mediaItem.value!.artUri, isNull);

    await handler.skipToPrevious();
    expect(service.currentIndex.value, 0);

    await handler.seek(const Duration(seconds: 5));
    await settle();
    expect(player.seeks, [const Duration(seconds: 5)]);
    expect(state().updatePosition, const Duration(seconds: 5));
  });

  test('headset buttons drive the player service', () async {
    await service.playAt(0);

    await handler.click();
    expect(player.playing, isFalse);
    await handler.click();
    expect(player.playing, isTrue);
    await handler.click(MediaButton.next);
    expect(service.currentIndex.value, 1);
    await handler.click(MediaButton.previous);
    expect(service.currentIndex.value, 0);
  });

  test('leaves the loading state after a skip while playing', () async {
    await service.playAt(0);
    player.holdLoads = true;
    final skip = service.next();
    await settle();
    expect(state().processingState, AudioProcessingState.loading);
    expect(state().updatePosition, Duration.zero);

    player.finishLoads();
    await skip;
    await settle();
    expect(state().processingState, AudioProcessingState.ready);
  });

  test('an idle player during a failure does not end the session', () async {
    await service.playAt(0);
    player.emit(ProcessingState.idle);
    await settle();

    expect(state().processingState, AudioProcessingState.ready);
  });

  test('stop ends the session until playback resumes', () async {
    await service.playAt(0);

    await handler.stop();
    player.emit(ProcessingState.ready);
    await settle();
    expect(player.playing, isFalse);
    expect(state().processingState, AudioProcessingState.idle);

    await service.togglePlayPause();
    await settle();
    expect(state().processingState, AudioProcessingState.ready);
    expect(state().playing, isTrue);
  });

  test('removing the app keeps music playing but drops a paused one', () async {
    await service.playAt(0);
    await handler.onTaskRemoved();
    expect(player.playing, isTrue);

    await service.togglePlayPause();
    await handler.onTaskRemoved();
    await settle();
    expect(state().processingState, AudioProcessingState.idle);
  });
}
