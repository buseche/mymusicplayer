import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';
import '../models/audio_track.dart';

/// Position in [after] of the track at [index] of [before], since new imports
/// shift the list under the one being played.
int? remapIndex(List<AudioTrack> before, int? index, List<AudioTrack> after) {
  if (index == null || index < 0 || index >= before.length) return null;
  final found = after.indexWhere((track) => track.id == before[index].id);
  return found < 0 ? null : found;
}

class AudioPlayerService{
  AudioPlayerService({AudioPlayer? player}) : _player = player ?? AudioPlayer() {
    // La cola vive en este servicio, asi que el reproductor no avanza solo.
    _player.processingStateStream
        .where((state) => state == ProcessingState.completed)
        .listen((_) => next());
  }

  final AudioPlayer _player;

  List<AudioTrack> _playlist = [];
  final ValueNotifier<int?> currentIndex = ValueNotifier<int?>(null);

  Stream<PlayerState> get playerStateStream => _player.playerStateStream;
  Stream<Duration> get positionStream => _player.positionStream;
  bool get isPlaying => _player.playing;

  AudioTrack? get currentTrack {
    final idx = currentIndex.value;
    if (idx == null || idx < 0 || idx >= _playlist.length) return null;
    return _playlist[idx];
  }

  void setPlaylist(List<AudioTrack> tracks) {
    final index = remapIndex(_playlist, currentIndex.value, tracks);
    _playlist = List.unmodifiable(tracks);
    currentIndex.value = index;
  }

  Future<void> playAt(int index) async {
    if (index < 0 || index >= _playlist.length) return;

    currentIndex.value = index;
    final track = _playlist[index];

    await _player.setFilePath(track.filePath);
    await _player.play();
  }

  Future<void> togglePlayPause() async {
    if (_player.playing) {
      await _player.pause();
      return;
    }

    if (currentIndex.value == null && _playlist.isNotEmpty) {
      await playAt(0);
      return;
    }

    await _player.play();
  }

  Future<void> next() async {
    final idx = currentIndex.value;
    if (idx == null || _playlist.isEmpty) return;

    final nextIndex = (idx + 1) % _playlist.length;
    await playAt(nextIndex);
  }

  Future<void> previous() async {
    final idx = currentIndex.value;
    if (idx == null || _playlist.isEmpty) return;

    // Si ya avanzó unos segundos, reinicia la pista actual (muy típico en reproductores).
    if (_player.position > const Duration(seconds: 3)) {
      await _player.seek(Duration.zero);
      return;
    }

    final prevIndex = (idx - 1 + _playlist.length) % _playlist.length;
    await playAt(prevIndex);
  }

  Future<void> dispose() async {
    currentIndex.dispose();
    await _player.dispose();
  }
}