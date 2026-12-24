import 'package:flutter/material.dart';

import '../models/artist_catalog.dart';
import '../models/audio_track.dart';
import '../models/sort_key.dart';
import '../services/audio_player_service.dart';
import '../services/tag_editor.dart';
import '../widgets/album_menu.dart';
import '../widgets/cover_image.dart';
import '../widgets/player_bar.dart';

/// Albums of one artist; playing from here queues only that artist.
class ArtistScreen extends StatefulWidget {
  final String artistKey;
  final AudioPlayerService audioService;
  final ValueNotifier<List<AudioTrack>> tracks;
  final ValueNotifier<bool> upgrading;
  final TagEditor tagEditor;

  /// Album to show first instead of the top of the page.
  final String? initialAlbum;

  const ArtistScreen({
    super.key,
    required this.artistKey,
    required this.audioService,
    required this.tracks,
    required this.upgrading,
    required this.tagEditor,
    this.initialAlbum,
  });

  @override
  State<ArtistScreen> createState() => _ArtistScreenState();
}

class _ArtistScreenState extends State<ArtistScreen> {
  late String _key = widget.artistKey;
  Set<int> _shown = const {};
  final _initialHeader = GlobalKey();

  @override
  void initState() {
    super.initState();
    if (widget.initialAlbum != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _showInitialAlbum());
    }
  }

  void _showInitialAlbum() {
    final header = _initialHeader.currentContext;
    if (header != null) Scrollable.ensureVisible(header);
  }

  AudioPlayerService get audioService => widget.audioService;
  ValueNotifier<List<AudioTrack>> get tracks => widget.tracks;
  ValueNotifier<bool> get upgrading => widget.upgrading;

  /// Correcting tags can rename the artist; the page follows its songs.
  ArtistEntry? _artist() {
    final catalog = buildArtistCatalog(tracks.value);
    final artist =
        catalog.where((entry) => entry.key == _key).firstOrNull ??
        catalog
            .where((entry) => entry.tracks.any((t) => _shown.contains(t.id)))
            .firstOrNull;
    if (artist != null) {
      _key = artist.key;
      _shown = {for (final track in artist.tracks) track.id};
    }
    return artist;
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: Listenable.merge([tracks, upgrading, audioService.track]),
      builder: (context, _) {
        final artist = _artist();
        final rows = artist == null ? const <Widget>[] : _rows(context, artist);

        return Scaffold(
          appBar: AppBar(title: Text(artist?.name ?? '')),
          // Sin carga diferida: para desplazarse a un album debe estar montado.
          body: SingleChildScrollView(child: Column(children: rows)),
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
      rows.add(_albumHeader(context, artist, album));
      for (final track in album.tracks) {
        rows.add(_song(track, position++));
      }
    }
    return rows;
  }

  Widget _albumHeader(
    BuildContext context,
    ArtistEntry artist,
    AlbumEntry album,
  ) {
    final textTheme = Theme.of(context).textTheme;
    final year = album.year;
    final wanted = widget.initialAlbum;
    final isInitial =
        wanted != null &&
        album.isNamed &&
        sortKey(album.name) == sortKey(wanted);

    return Padding(
      key: isInitial ? _initialHeader : null,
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
          AlbumMenu(
            editor: widget.tagEditor,
            artist: artist.key.isEmpty ? null : artist.name,
            album: album,
            // Durante la actualizacion las filas aun pueden cambiar.
            enabled: !upgrading.value,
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
    // Se copian los datos para que la cola no retenga esta pantalla.
    final key = _key;
    final ids = _shown;
    audioService.playQueue(
      position,
      select: (library) => tracksOfArtist(library, key, keeping: ids),
    );
  }
}
