import 'artist_catalog.dart';
import 'audio_track.dart';
import 'sort_key.dart';

class SongMatch {
  /// Index in the library, to play the song with all of it as queue.
  final int position;
  final AudioTrack track;

  const SongMatch(this.position, this.track);
}

class AlbumMatch {
  final ArtistEntry artist;
  final AlbumEntry album;

  const AlbumMatch(this.artist, this.album);
}

class SearchResults {
  final List<SongMatch> songs;
  final List<ArtistEntry> artists;
  final List<AlbumMatch> albums;

  const SearchResults({
    this.songs = const [],
    this.artists = const [],
    this.albums = const [],
  });

  bool get isEmpty => songs.isEmpty && artists.isEmpty && albums.isEmpty;
}

/// Search keys of one library, prepared once so that typing stays smooth.
class SearchIndex {
  SearchIndex(this.library)
    : _songs = [
        for (final (position, track) in library.indexed)
          (
            _fold('${track.title} ${track.artist ?? ''} ${track.album ?? ''}'),
            SongMatch(position, track),
          ),
      ] {
    for (final artist in buildArtistCatalog(library)) {
      // Los nombres de relleno no salen de las etiquetas: no se buscan.
      if (artist.key.isNotEmpty) _artists.add((_fold(artist.name), artist));
      for (final album in artist.albums) {
        if (album.isNamed) {
          _albums.add((_fold(album.name), AlbumMatch(artist, album)));
        }
      }
    }
  }

  final List<AudioTrack> library;
  final List<(String, SongMatch)> _songs;
  final List<(String, ArtistEntry)> _artists = [];
  final List<(String, AlbumMatch)> _albums = [];

  SearchResults search(String query) {
    final words = _fold(query).split(' ')..removeWhere((word) => word.isEmpty);
    if (words.isEmpty) return const SearchResults();

    List<T> matching<T>(List<(String, T)> entries) => [
      for (final (key, value) in entries)
        if (words.every(key.contains)) value,
    ];

    return SearchResults(
      songs: matching(_songs),
      artists: matching(_artists),
      albums: matching(_albums),
    );
  }
}

// Al buscar, a diferencia de al ordenar, la ñ tambien se encuentra con "n".
String _fold(String text) => sortKey(text).replaceAll('n~', 'n');
