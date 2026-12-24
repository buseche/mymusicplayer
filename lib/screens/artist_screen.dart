import 'package:flutter/material.dart';

import '../models/artist_catalog.dart';
import '../models/audio_track.dart';
import '../services/audio_player_service.dart';
import '../widgets/cover_image.dart';
import '../widgets/player_bar.dart';

/// Albums of one artist; playing from here queues only that artist.
class ArtistScreen extends StatelessWidget {
  final String artistKey;
  final AudioPlayerService audioService;
  final ValueNotifier<List<AudioTrack>> tracks;
  final ValueNotifier<bool> upgrading;

  const ArtistScreen({
    super.key,
    required this.artistKey,
    required this.audioService,
    required this.tracks,
    required this.upgrading,
  });

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([tracks, upgrading, audioService.track]),
      builder: (context, _) {
        final artist = buildArtistCatalog(
          tracks.value,
        ).where((entry) => entry.key == artistKey).firstOrNull;
        final rows = artist == null ? const <Widget>[] : _rows(context, artist);

        return Scaffold(
          appBar: AppBar(title: Text(artist?.name ?? '')),
          body: ListView.builder(
            itemCount: rows.length,
            itemBuilder: (context, index) => rows[index],
          ),
          bottomNavigationBar: PlayerBar(audioService: audioService),
        );
      },
    );
  }

  List<Widget> _rows(BuildContext context, ArtistEntry artist) {
    final rows = <Widget>[];
    // Posicion dentro de la cola del artista, que sigue el orden mostrado.
    var position = 0;
    for (final album in artist.albums) {
      rows.add(_albumHeader(context, album));
      for (final track in album.tracks) {
        rows.add(_song(track, position++));
      }
    }
    return rows;
  }

  Widget _albumHeader(BuildContext context, AlbumEntry album) {
    final textTheme = Theme.of(context).textTheme;
    final year = album.year;

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
      child: Row(
        children: [
          SizedBox.square(
            dimension: 72,
            child: CoverImage(
              path: album.coverPath,
              size: 72,
              placeholder: const Icon(Icons.album, size: 48),
            ),
          ),
          const SizedBox(width: 16),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(album.name, style: textTheme.titleMedium),
                if (year != null) Text('$year', style: textTheme.bodySmall),
              ],
            ),
          ),
        ],
      ),
    );
  }

  Widget _song(AudioTrack track, int position) {
    final isCurrent = audioService.track.value?.id == track.id;
    final number = track.trackNumber;

    return ListTile(
      leading: SizedBox(
        width: 32,
        child: Center(
          child: isCurrent
              ? const Icon(Icons.graphic_eq, color: Colors.indigo)
              : number == null
              ? const Icon(Icons.music_note)
              : Text('$number'),
        ),
      ),
      title: Text(
        track.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontWeight: isCurrent ? FontWeight.bold : null),
      ),
      onTap: upgrading.value ? null : () => _play(position),
    );
  }

  void _play(int position) {
    // La clave se copia para que la cola no retenga esta pantalla.
    final key = artistKey;
    audioService.playQueue(
      position,
      select: (library) => tracksOfArtist(library, key),
    );
  }
}
