import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../models/audio_track.dart';
import '../screens/now_playing_route.dart';
import '../services/audio_player_service.dart';

class PlayerBar extends StatelessWidget {
  final AudioPlayerService audioService;

  const PlayerBar({super.key, required this.audioService});

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 8,
      // Material queda fuera de SafeArea para pintar tambien detras de la barra del sistema.
      child: SafeArea(
        top: false,
        child: InkWell(
          onTap: () => _openNowPlaying(context),
          child: Padding(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            child: Row(
              children: [
                Expanded(
                  child: ValueListenableBuilder<AudioTrack?>(
                    valueListenable: audioService.track,
                    builder: (context, track, _) => _nowPlaying(context, track),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.skip_previous),
                  onPressed: audioService.previous,
                ),
                StreamBuilder<PlayerState>(
                  stream: audioService.playerStateStream,
                  builder: (context, snapshot) {
                    final playing = snapshot.data?.playing ?? false;
                    return IconButton(
                      icon: Icon(
                        playing ? Icons.pause_circle : Icons.play_circle,
                      ),
                      iconSize: 36,
                      onPressed: audioService.togglePlayPause,
                    );
                  },
                ),
                IconButton(
                  icon: const Icon(Icons.skip_next),
                  onPressed: audioService.next,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  void _openNowPlaying(BuildContext context) {
    // Un segundo toque durante la animacion abriria otra vista encima.
    final onTop = ModalRoute.of(context)?.isCurrent ?? true;
    if (!onTop || audioService.track.value == null) return;

    // Sin esto el teclado de la busqueda quedaria sobre el reproductor.
    FocusManager.instance.primaryFocus?.unfocus();
    Navigator.of(context).push(NowPlayingRoute(audioService));
  }

  Widget _nowPlaying(BuildContext context, AudioTrack? track) {
    final artist = track?.artist;

    return Column(
      mainAxisSize: MainAxisSize.min,
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Text(
          track?.title ?? 'Sin reproducción',
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
        ),
        if (artist != null)
          Text(
            artist,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodySmall,
          ),
      ],
    );
  }
}
