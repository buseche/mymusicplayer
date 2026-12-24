import 'dart:async';

import 'package:flutter_test/flutter_test.dart';
import 'package:just_audio/just_audio.dart';

class FakePlayer extends Fake implements AudioPlayer {
  final _processing = StreamController<ProcessingState>.broadcast(sync: true);
  final _states = StreamController<PlayerState>.broadcast(sync: true);
  final _events = StreamController<PlaybackEvent>.broadcast(sync: true);
  final _positions = StreamController<Duration>.broadcast(sync: true);

  final loaded = <String>[];
  final missing = <String>{};
  final seeks = <Duration>[];

  /// While true, loads stay pending until [finishLoads].
  bool holdLoads = false;
  Completer<void>? _pending;

  @override
  bool playing = false;

  @override
  Duration position = Duration.zero;

  @override
  Duration? duration;

  @override
  ProcessingState processingState = ProcessingState.idle;

  @override
  Stream<ProcessingState> get processingStateStream => _processing.stream;

  @override
  Stream<PlayerState> get playerStateStream => _states.stream;

  @override
  Stream<PlaybackEvent> get playbackEventStream => _events.stream;

  void emit(ProcessingState state) {
    processingState = state;
    _processing.add(state);
    _states.add(PlayerState(playing, state));
    _events.add(PlaybackEvent(processingState: state));
  }

  @override
  Stream<Duration> get positionStream => _positions.stream;

  void advanceTo(Duration value) {
    position = value;
    _positions.add(value);
  }

  void finishLoads() {
    holdLoads = false;
    _pending?.complete();
    _pending = null;
  }

  @override
  Future<Duration?> setFilePath(
    String filePath, {
    Duration? initialPosition,
    bool preload = true,
    dynamic tag,
  }) async {
    loaded.add(filePath);
    // Like just_audio, a new load interrupts the one still in flight.
    _pending?.completeError(PlayerInterruptedException('superseded'));
    _pending = null;
    if (holdLoads) {
      final pending = _pending = Completer<void>();
      await pending.future;
    }
    if (missing.contains(filePath)) throw PlayerException(0, 'missing', 0);
    position = Duration.zero;
    emit(ProcessingState.ready);
    return duration;
  }

  @override
  Future<void> play() async {
    if (playing) return;
    playing = true;
    emit(processingState);
  }

  @override
  Future<void> pause() async {
    if (!playing) return;
    playing = false;
    emit(processingState);
  }

  @override
  Future<void> seek(Duration? position, {int? index}) async {
    seeks.add(position!);
    this.position = position;
    emit(processingState);
  }
}
