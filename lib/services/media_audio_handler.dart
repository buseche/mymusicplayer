import 'dart:async';
import 'dart:io';

import 'package:audio_service/audio_service.dart';
import 'package:flutter/foundation.dart';
import 'package:just_audio/just_audio.dart';

import '../models/audio_track.dart';
import 'audio_player_service.dart';

/// Exposes [AudioPlayerService] to the notification, the lock screen and the
/// headset buttons. It holds no playback state of its own, so the app and the
/// system controls cannot drift apart.
class MediaAudioHandler extends BaseAudioHandler with SeekHandler {
  MediaAudioHandler(
    this._player, {
    this.metadataDelay = const Duration(milliseconds: 150),
  }) {
    _player.playbackEventStream.listen(
      (_) => _publish(),
      // Los fallos de carga ya los resuelve el servicio de reproduccion.
      onError: (Object error) => debugPrint('Playback event error: $error'),
    );
    _player.playerStateStream.listen((_) => _publish(), onError: (_) {});
    _player.track.addListener(_publish);
    _player.isLoading.addListener(_publish);
  }

  final AudioPlayerService _player;

  /// The plugin decodes covers off the main thread, so a burst of skips could
  /// arrive out of order. Only the track that settles is sent.
  final Duration metadataDelay;

  bool _stopped = false;
  Timer? _metadataTimer;
  MediaItem? _pendingItem;

  @override
  Future<void> play() => _player.play();

  @override
  Future<void> pause() => _player.pause();

  @override
  Future<void> click([MediaButton button = MediaButton.media]) =>
      switch (button) {
        MediaButton.media => _player.togglePlayPause(),
        MediaButton.next => _player.next(),
        MediaButton.previous => _player.previous(),
      };

  @override
  Future<void> skipToNext() => _player.next();

  @override
  Future<void> skipToPrevious() => _player.previous();

  @override
  Future<void> seek(Duration position) => _player.seek(position);

  @override
  Future<void> stop() async {
    await _player.pause();
    _stopped = true;
    _publish();
  }

  @override
  Future<void> onTaskRemoved() async {
    if (!_player.isPlaying) await stop();
  }

  void _publish() {
    _publishItem();
    _publishState();
  }

  void _publishState() {
    final playing = _player.isPlaying;
    if (playing) _stopped = false;
    final loading = _player.isLoading.value;

    playbackState.add(
      PlaybackState(
        controls: [
          MediaControl.skipToPrevious,
          playing ? MediaControl.pause : MediaControl.play,
          MediaControl.skipToNext,
          // El servicio sigue en primer plano en pausa; esto permite cerrarlo.
          if (!playing) MediaControl.stop,
        ],
        androidCompactActionIndices: const [0, 1, 2],
        systemActions: const {MediaAction.seek},
        processingState: _processingState(loading),
        playing: playing,
        updatePosition: loading ? Duration.zero : _player.position,
      ),
    );
  }

  AudioProcessingState _processingState(bool loading) {
    // "idle" cierra el servicio de Android, asi que solo se usa al detener.
    if (_stopped || _player.currentTrack == null) {
      return AudioProcessingState.idle;
    }
    if (loading) return AudioProcessingState.loading;

    return switch (_player.processingState) {
      ProcessingState.idle ||
      ProcessingState.ready => AudioProcessingState.ready,
      ProcessingState.loading => AudioProcessingState.loading,
      ProcessingState.buffering => AudioProcessingState.buffering,
      ProcessingState.completed => AudioProcessingState.completed,
    };
  }

  void _publishItem() {
    final track = _player.currentTrack;
    if (track == null) {
      if (_pendingItem == null) return;
      _pendingItem = null;
      _metadataTimer?.cancel();
      mediaItem.add(null);
      return;
    }

    final item = _toMediaItem(track);
    if (_sameItem(item, _pendingItem)) return;
    _pendingItem = item;
    _metadataTimer?.cancel();
    _metadataTimer = Timer(metadataDelay, () => mediaItem.add(item));
  }

  MediaItem _toMediaItem(AudioTrack track) {
    final cover = track.coverPath;
    final loaded = _player.isLoading.value ? null : _player.duration;

    return MediaItem(
      id: '${track.id}',
      title: track.title,
      artist: track.artist,
      album: track.album,
      duration:
          loaded ??
          (track.durationMs > 0
              ? Duration(milliseconds: track.durationMs)
              : null),
      // El plugin falla con una caratula que ya no existe.
      artUri: cover != null && File(cover).existsSync()
          ? Uri.file(cover)
          : null,
    );
  }

  // MediaItem solo compara el id.
  bool _sameItem(MediaItem a, MediaItem? b) =>
      b != null &&
      a.id == b.id &&
      a.title == b.title &&
      a.artist == b.artist &&
      a.album == b.album &&
      a.duration == b.duration &&
      a.artUri == b.artUri;
}
