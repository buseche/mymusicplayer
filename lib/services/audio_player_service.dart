import 'dart:async';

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

/// Picks and orders the tracks of a queue out of the whole library.
typedef QueueSelector = List<AudioTrack> Function(List<AudioTrack> library);

List<AudioTrack> wholeLibrary(List<AudioTrack> library) => library;

class AudioPlayerService {
  AudioPlayerService({AudioPlayer? player})
    : _player = player ?? AudioPlayer() {
    // La cola vive en este servicio, asi que el reproductor no avanza solo.
    _player.processingStateStream
        .where((state) => state == ProcessingState.completed)
        .listen((_) {
          // Un aviso atrasado de la pista anterior saltaria la que se carga.
          if (!isLoading.value) next();
        });
  }

  final AudioPlayer _player;

  List<AudioTrack> _library = [];
  QueueSelector _queueSelector = wholeLibrary;
  List<AudioTrack> _playlist = [];
  final ValueNotifier<int?> currentIndex = ValueNotifier<int?>(null);
  final ValueNotifier<AudioTrack?> track = ValueNotifier<AudioTrack?>(null);
  final ValueNotifier<bool> isLoading = ValueNotifier<bool>(false);

  int _request = 0;
  bool _loaded = false;
  bool _wantsToPlay = false;

  Stream<PlayerState> get playerStateStream => _player.playerStateStream;
  Stream<PlaybackEvent> get playbackEventStream => _player.playbackEventStream;
  Stream<Duration> get positionStream => _player.positionStream;
  Duration get position => _player.position;
  Duration? get duration => _player.duration;
  ProcessingState get processingState => _player.processingState;
  bool get isPlaying => _player.playing;

  AudioTrack? get currentTrack {
    final idx = currentIndex.value;
    if (idx == null || idx < 0 || idx >= _playlist.length) return null;
    return _playlist[idx];
  }

  /// Replaces the library; the queue is rebuilt the same way it was chosen.
  void setPlaylist(List<AudioTrack> tracks) {
    final current = currentTrack;
    _library = List.unmodifiable(tracks);
    final queue = List<AudioTrack>.unmodifiable(_queueSelector(_library));
    final index = remapIndex(_playlist, currentIndex.value, queue);
    _playlist = queue;
    _select(index);

    if (current == null) return;
    if (index == null) {
      _unload();
    } else if (queue[index].filePath != current.filePath &&
        (_loaded || isLoading.value)) {
      unawaited(_reload(index));
    }
  }

  /// Makes what [select] returns the queue and plays its track at [index].
  Future<void> playQueue(
    int index, {
    QueueSelector select = wholeLibrary,
  }) async {
    final queue = List<AudioTrack>.unmodifiable(select(_library));
    if (index < 0 || index >= queue.length) return;

    _queueSelector = select;
    _playlist = queue;
    // Antes de cargar: con el indice viejo sobre la cola nueva la notificacion
    // podria quedarse sin pista y cerrar el servicio.
    _select(index);
    await playAt(index);
  }

  Future<void> playAt(int index) => _load(index, step: 1);

  Future<void> play() async {
    _wantsToPlay = true;
    // La carga en curso arranca la reproduccion al terminar.
    if (isLoading.value) return;

    if (!_loaded || currentIndex.value == null) {
      await playAt(currentIndex.value ?? 0);
      return;
    }
    _startPlayback();
  }

  Future<void> pause() async {
    _wantsToPlay = false;
    await _player.pause();
  }

  Future<void> togglePlayPause() {
    final active = isLoading.value ? _wantsToPlay : _player.playing;
    return active ? pause() : play();
  }

  Future<void> seek(Duration position) async {
    if (!_loaded) return;
    await _player.seek(position.isNegative ? Duration.zero : position);
  }

  Future<void> next() async {
    final idx = currentIndex.value;
    if (idx == null || _playlist.isEmpty) return;

    await _load((idx + 1) % _playlist.length, step: 1);
  }

  Future<void> previous() async {
    final idx = currentIndex.value;
    if (idx == null || _playlist.isEmpty) return;

    // Si ya avanzó unos segundos, reinicia la pista actual (muy típico en reproductores).
    // Mientras carga, la posicion aun es la de la pista anterior.
    if (!isLoading.value && _player.position > const Duration(seconds: 3)) {
      await _player.seek(Duration.zero);
      return;
    }

    await _load((idx - 1 + _playlist.length) % _playlist.length, step: -1);
  }

  Future<void> dispose() async {
    currentIndex.dispose();
    track.dispose();
    isLoading.dispose();
    await _player.dispose();
  }

  /// Loads the track at [start]; unreadable files are skipped towards [step].
  Future<void> _load(int start, {required int step}) async {
    if (start < 0 || start >= _playlist.length) return;

    final request = ++_request;
    _wantsToPlay = true;
    _loaded = false;
    isLoading.value = true;

    var index = start;
    for (var attempt = 0; attempt < _playlist.length; attempt++) {
      _select(index);
      final path = _playlist[index].filePath;
      try {
        await _player.setFilePath(path);
      } on PlayerInterruptedException {
        if (request == _request) isLoading.value = false;
        return;
      } catch (error) {
        if (request != _request) return;
        debugPrint('Could not play $path: $error');
        index = ((currentIndex.value ?? index) + step) % _playlist.length;
        continue;
      }
      // Una peticion mas reciente manda sobre esta.
      if (request != _request) return;

      _loaded = true;
      isLoading.value = false;
      if (_wantsToPlay) _startPlayback();
      return;
    }

    isLoading.value = false;
    await pause();
  }

  /// The track being played left the library.
  void _unload() {
    _request++;
    _loaded = false;
    isLoading.value = false;
    unawaited(pause());
  }

  /// The file of the current track moved; carries on where it was.
  Future<void> _reload(int index) async {
    final position = _player.position;
    final resume = _player.playing;
    final loading = _load(index, step: 1);
    final request = _request;
    _wantsToPlay = resume;
    await loading;
    if (request == _request) await seek(position);
  }

  void _select(int? index) {
    currentIndex.value = index;
    track.value = currentTrack;
  }

  // play() no termina hasta que la pista para, asi que no se puede esperar.
  void _startPlayback() {
    unawaited(
      _player.play().catchError((Object error) {
        debugPrint('Playback failed: $error');
      }),
    );
  }
}
