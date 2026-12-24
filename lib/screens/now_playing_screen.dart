import 'dart:math';

import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../models/audio_track.dart';
import '../services/audio_player_service.dart';
import '../widgets/cover_image.dart';
import '../widgets/seek_bar.dart';

/// Full view of the track being played. The route decides how it moves; this
/// widget only turns the gesture into drag events.
class NowPlayingScreen extends StatelessWidget {
  static const _flingVelocity = 700.0;
  static const _closeFraction = 0.25;

  final AudioPlayerService audioService;
  final VoidCallback onDragStart;
  final ValueChanged<double> onDragUpdate;
  final void Function({required bool close}) onDragEnd;

  const NowPlayingScreen({
    super.key,
    required this.audioService,
    required this.onDragStart,
    required this.onDragUpdate,
    required this.onDragEnd,
  });

  @override
  Widget build(BuildContext context) {
    final height = MediaQuery.sizeOf(context).height;
    var dragged = 0.0;

    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onVerticalDragStart: (_) {
        dragged = 0;
        onDragStart();
      },
      onVerticalDragUpdate: (details) {
        final delta = details.delta.dy / height;
        dragged = max(0, dragged + delta);
        onDragUpdate(delta);
      },
      onVerticalDragEnd: (details) {
        final velocity = details.primaryVelocity ?? 0;
        final far = dragged > _closeFraction && velocity > -_flingVelocity;
        onDragEnd(close: velocity > _flingVelocity || far);
      },
      onVerticalDragCancel: () => onDragEnd(close: false),
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.keyboard_arrow_down),
            tooltip: 'Cerrar',
            onPressed: () => Navigator.of(context).maybePop(),
          ),
        ),
        body: SafeArea(
          top: false,
          child: ValueListenableBuilder<AudioTrack?>(
            valueListenable: audioService.track,
            builder: (context, track, _) => _layout(context, track),
          ),
        ),
      ),
    );
  }

  Widget _layout(BuildContext context, AudioTrack? track) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final cover = Expanded(child: _cover(context, track));
        // Con poco alto o letra grande se encoge en vez de desbordar; un
        // scroll se quedaria con el gesto de cerrar.
        Widget panel(double width, double maxHeight) => ConstrainedBox(
          constraints: BoxConstraints(maxHeight: maxHeight),
          child: FittedBox(
            fit: BoxFit.scaleDown,
            child: SizedBox(width: width, child: _panel(context, track)),
          ),
        );

        if (constraints.maxWidth > constraints.maxHeight) {
          final half = constraints.maxWidth / 2;
          return Row(
            children: [
              cover,
              SizedBox(
                width: half,
                child: Center(child: panel(half, constraints.maxHeight)),
              ),
            ],
          );
        }
        // El resto del alto queda reservado para que la caratula no desaparezca.
        return Column(
          children: [
            cover,
            panel(constraints.maxWidth, constraints.maxHeight * 0.7),
          ],
        );
      },
    );
  }

  Widget _cover(BuildContext context, AudioTrack? track) {
    final colors = Theme.of(context).colorScheme;

    return Padding(
      padding: const EdgeInsets.all(24),
      child: LayoutBuilder(
        builder: (context, constraints) {
          // Nunca cero: la decodificacion exige un ancho positivo.
          final side = max(1.0, constraints.biggest.shortestSide);

          return Center(
            child: ClipRRect(
              borderRadius: BorderRadius.circular(16),
              child: SizedBox.square(
                dimension: side,
                child: CoverImage(
                  path: track?.coverPath,
                  size: side,
                  placeholder: ColoredBox(
                    color: colors.surfaceContainerHighest,
                    child: Icon(
                      Icons.music_note,
                      size: side / 2,
                      color: colors.onSurfaceVariant,
                    ),
                  ),
                ),
              ),
            ),
          );
        },
      ),
    );
  }

  Widget _panel(BuildContext context, AudioTrack? track) {
    final textTheme = Theme.of(context).textTheme;
    Widget line(String text, TextStyle? style) => Text(
      text,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      textAlign: TextAlign.center,
      style: style,
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(24, 0, 24, 16),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          line(track?.title ?? 'Sin reproducción', textTheme.titleLarge),
          if (track?.artist case final artist?)
            line(artist, textTheme.titleMedium),
          if (track?.album case final album?) line(album, textTheme.bodyMedium),
          const SizedBox(height: 16),
          // La clave descarta un arrastre a medias cuando cambia la pista.
          SeekBar(key: ValueKey(track?.id), audioService: audioService),
          _controls(),
        ],
      ),
    );
  }

  Widget _controls() {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceEvenly,
      children: [
        IconButton(
          icon: const Icon(Icons.skip_previous),
          iconSize: 40,
          tooltip: 'Anterior',
          onPressed: audioService.previous,
        ),
        StreamBuilder<PlayerState>(
          stream: audioService.playerStateStream,
          builder: (context, snapshot) {
            final playing = snapshot.data?.playing ?? audioService.isPlaying;
            return IconButton(
              icon: Icon(playing ? Icons.pause_circle : Icons.play_circle),
              iconSize: 64,
              tooltip: playing ? 'Pausar' : 'Reproducir',
              onPressed: audioService.togglePlayPause,
            );
          },
        ),
        IconButton(
          icon: const Icon(Icons.skip_next),
          iconSize: 40,
          tooltip: 'Siguiente',
          onPressed: audioService.next,
        ),
      ],
    );
  }
}
