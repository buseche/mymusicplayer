import 'package:audio_service/audio_service.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';
import 'package:mymusicplayer/models/audio_track.dart';
import 'package:mymusicplayer/services/audio_player_service.dart';
import 'package:mymusicplayer/services/media_audio_handler.dart';

import 'support/fake_player.dart';

const _anaTwo = AudioTrack(id: 1, title: 'two', artist: 'Ana', filePath: '/1');
const _beto = AudioTrack(id: 2, title: 'beto', artist: 'Beto', filePath: '/2');
const _anaOne = AudioTrack(id: 3, title: 'one', artist: 'Ana', filePath: '/3');
const _library = [_anaTwo, _beto, _anaOne];

List<AudioTrack> _ana(List<AudioTrack> library) =>
    library.where((t) => t.artist == 'Ana').toList()
      ..sort((a, b) => a.title.compareTo(b.title));

void main() {
  late FakePlayer player;
  late AudioPlayerService service;

  setUp(() {
    player = FakePlayer();
    service = AudioPlayerService(player: player)..setPlaylist(_library);
  });

  Future<void> finishTrack() async {
    // Held so the fake does not emit from inside its own completion event.
    player.holdLoads = true;
    player.emit(ProcessingState.completed);
    player.finishLoads();
    await pumpEventQueue();
  }

  test('next, previous and auto-advance stay inside the queue', () async {
    await service.playQueue(0, select: _ana);
    expect(service.currentTrack, _anaOne);

    await service.next();
    expect(service.currentTrack, _anaTwo);
    await finishTrack();
    expect(service.currentTrack, _anaOne);
    await service.previous();
    expect(service.currentTrack, _anaTwo);
    expect(player.loaded, isNot(contains('/2')));
  });

  test('playing from the library restores the whole queue', () async {
    await service.playQueue(0, select: _ana);
    await service.playQueue(1);

    expect(service.currentTrack, _beto);
    await service.next();
    expect(service.currentTrack, _anaOne);
  });

  test('a library refresh keeps an artist queue', () async {
    await service.playQueue(1, select: _ana);
    const added = AudioTrack(
      id: 4,
      title: 'six',
      artist: 'Ana',
      filePath: '/4',
    );
    const other = AudioTrack(id: 5, title: 'x', artist: 'Beto', filePath: '/5');

    service.setPlaylist([added, other, ..._library]);

    expect(service.currentTrack, _anaTwo);
    await service.next();
    expect(service.currentTrack, _anaOne);
    await service.next();
    expect(service.currentTrack, added);
  });

  test('announces the new track when only the queue changes', () async {
    await service.playQueue(0);
    final seen = <String?>[];
    service.track.addListener(() => seen.add(service.track.value?.title));

    await service.playQueue(0, select: _ana);

    expect(seen, ['one']);
  });

  test(
    'switching queues never leaves the notification without a track',
    () async {
      final handler = MediaAudioHandler(service, metadataDelay: Duration.zero);
      await service.playQueue(2);
      final states = <AudioProcessingState>[];
      handler.playbackState.listen((s) => states.add(s.processingState));
      await pumpEventQueue();

      await service.playQueue(1, select: _ana);
      await Future<void>.delayed(const Duration(milliseconds: 5));

      expect(states, isNot(contains(AudioProcessingState.idle)));
      expect(handler.mediaItem.value!.title, 'two');
    },
  );

  test('ignores an index outside the requested queue', () async {
    await service.playQueue(0);
    await service.playQueue(5, select: _ana);
    await service.next();

    expect(service.currentTrack, _beto);
  });
}
