import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';

import '../models/audio_track.dart';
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
    );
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
