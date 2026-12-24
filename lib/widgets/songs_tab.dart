import 'package:flutter/material.dart';

import '../models/audio_track.dart';
import '../services/audio_player_service.dart';
import 'track_tile.dart';

/// The whole library; playing from here queues all of it.
class SongsTab extends StatelessWidget {
  final AudioPlayerService audioService;
  final ValueNotifier<List<AudioTrack>> tracks;
  final ValueNotifier<bool> upgrading;

  const SongsTab({
    super.key,
    required this.audioService,
    required this.tracks,
    required this.upgrading,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([tracks, upgrading, audioService.track]),
      builder: (context, _) {
        final songs = tracks.value;
        if (songs.isEmpty) {
          return const Center(child: Text('No hay audios indexados aún.'));
        }

        final currentId = audioService.track.value?.id;
        return ListView.builder(
          key: const PageStorageKey('songs'),
          itemCount: songs.length,
          itemBuilder: (context, index) => TrackTile(
            track: songs[index],
            isCurrent: songs[index].id == currentId,
            onTap: upgrading.value ? null : () => audioService.playQueue(index),
          ),
        );
      },
    );
  }
}
