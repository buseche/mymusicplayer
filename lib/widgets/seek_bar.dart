import 'dart:math';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';

import '../services/audio_player_service.dart';

/// Progress of the current track. While the user scrubs, the thumb follows the
/// finger and the player is only told where to go on release.
class SeekBar extends StatefulWidget {
  final AudioPlayerService audioService;

  const SeekBar({super.key, required this.audioService});

  @override
  State<SeekBar> createState() => _SeekBarState();
}

class _SeekBarState extends State<SeekBar> {
  double? _scrub;
  Offset _down = Offset.zero;
  Offset _moved = Offset.zero;

  AudioPlayerService get _player => widget.audioService;

  // Un toque que acaba en deslizamiento vertical es para cerrar la vista, pero
  // el Slider igual da el valor por elegido al perder el gesto.
  bool get _swipedAway =>
      _moved.dy.abs() > kTouchSlop && _moved.dy.abs() > _moved.dx.abs();

  Future<void> _release(double value) async {
    if (!mounted) return;
    if (_swipedAway) {
      setState(() => _scrub = null);
      return;
    }
    setState(() => _scrub = value);
    try {
      await _player.seek(Duration(milliseconds: value.round()));
    } catch (error) {
      debugPrint('Seek failed: $error');
    }
    // Otro arrastre pudo empezar mientras tanto.
    if (mounted && _scrub == value) setState(() => _scrub = null);
  }

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<bool>(
      valueListenable: _player.isLoading,
      builder: (context, loading, _) => StreamBuilder<Duration>(
        stream: _player.positionStream,
        builder: (context, _) => _bar(context, loading),
      ),
    );
  }

  Widget _bar(BuildContext context, bool loading) {
    // Mientras carga, el reproductor aun informa la pista anterior.
    final total =
        (loading ? null : _player.duration) ??
        Duration(milliseconds: _player.currentTrack?.durationMs ?? 0);
    final length = total.inMilliseconds.toDouble();
    final position = loading ? 0 : _player.position.inMilliseconds;
    final value = min(max(_scrub ?? position.toDouble(), 0.0), length);
    final seekable = !loading && length > 0;

    return Column(
      children: [
        Listener(
          onPointerDown: (event) {
            _down = event.position;
            _moved = Offset.zero;
          },
          onPointerMove: (event) => _moved = event.position - _down,
          child: Slider(
            value: value,
            max: length > 0 ? length : 1,
            onChanged: seekable ? (v) => setState(() => _scrub = v) : null,
            onChangeEnd: seekable ? _release : null,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: 16),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Text(_clock(Duration(milliseconds: value.round()))),
              Text(_clock(total)),
            ],
          ),
        ),
      ],
    );
  }

  String _clock(Duration time) {
    String two(int n) => '$n'.padLeft(2, '0');
    final seconds = two(time.inSeconds % 60);
    if (time.inHours == 0) return '${time.inMinutes}:$seconds';
    return '${time.inHours}:${two(time.inMinutes % 60)}:$seconds';
  }
}
