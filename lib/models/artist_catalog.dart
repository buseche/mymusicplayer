import 'audio_track.dart';
import 'sort_key.dart';

const unknownArtistName = 'Artista desconocido';
const unknownAlbumName = 'Sin álbum';

class AlbumEntry {
  final String name;
  final bool isNamed;
  final int? year;
  final String? coverPath;

  /// Ordered by disc, track number, then title.
  final List<AudioTrack> tracks;

  const AlbumEntry({
    required this.name,
    required this.isNamed,
    required this.tracks,
    this.year,
    this.coverPath,
  });
}

class ArtistEntry {
  /// Stays the same when new imports change the spelling shown.
  final String key;
  final String name;
  final List<AlbumEntry> albums;

  const ArtistEntry({
    required this.key,
    required this.name,
    required this.albums,
  });

  /// Index letter; null for the unknown artist.
  String? get section {
    if (key.isEmpty) return null;
    if (key.startsWith('n~')) return 'Ñ';
    final initial = key[0].toUpperCase();
    return RegExp('[A-Z]').hasMatch(initial) ? initial : '#';
  }

  /// Every song of the artist in the order the albums show them.
  List<AudioTrack> get tracks => [for (final album in albums) ...album.tracks];

  int get songCount =>
      albums.fold(0, (count, album) => count + album.tracks.length);

  int get namedAlbumCount => albums.where((album) => album.isNamed).length;
}

/// Artists in index order, the unknown one last.
List<ArtistEntry> buildArtistCatalog(List<AudioTrack> library) {
  final artists = [
    for (final MapEntry(:key, value: tracks) in _groupByArtist(library).entries)
      ArtistEntry(
        key: key,
        name: key.isEmpty
            ? unknownArtistName
            : _usualSpelling(tracks.map((track) => track.artist!)),
        albums: _albums(tracks),
      ),
  ];
  return artists..sort(_compareArtists);
}

/// Queue of one artist, taken from the whole library. The tracks in [keeping]
/// stay even if a tag correction moved them to another artist.
List<AudioTrack> tracksOfArtist(
  List<AudioTrack> library,
  String key, {
  Set<int> keeping = const {},
}) => [
  for (final artist in buildArtistCatalog([
    for (final track in library)
      if (keeping.contains(track.id) || sortKey(track.artist ?? '') == key)
        track,
  ]))
    ...artist.tracks,
];

Map<String, List<AudioTrack>> _groupByArtist(List<AudioTrack> tracks) {
  final groups = <String, List<AudioTrack>>{};
  for (final track in tracks) {
    groups.putIfAbsent(sortKey(track.artist ?? ''), () => []).add(track);
  }
  return groups;
}

/// The most frequent way the files write a name.
String _usualSpelling(Iterable<String> spellings) {
  final counts = <String, int>{};
  for (final spelling in spellings) {
    counts.update(spelling.trim(), (count) => count + 1, ifAbsent: () => 1);
  }
  final ranked = counts.keys.toList()
    ..sort((a, b) {
      final byCount = counts[b]!.compareTo(counts[a]!);
      return byCount != 0 ? byCount : a.compareTo(b);
    });
  return ranked.first;
}

List<AlbumEntry> _albums(List<AudioTrack> tracks) {
  final groups = <String, List<AudioTrack>>{};
  for (final track in tracks) {
    groups.putIfAbsent(sortKey(track.album ?? ''), () => []).add(track);
  }

  final albums = [
    for (final MapEntry(:key, value: songs) in groups.entries)
      _album(key, songs..sort(_compareSongs)),
  ];
  return albums..sort(_compareAlbums);
}

AlbumEntry _album(String key, List<AudioTrack> songs) {
  final years = songs.map((song) => song.year).nonNulls.toList()..sort();

  return AlbumEntry(
    name: key.isEmpty
        ? unknownAlbumName
        : _usualSpelling(songs.map((song) => song.album!)),
    isNamed: key.isNotEmpty,
    year: key.isEmpty ? null : years.firstOrNull,
    coverPath: songs.map((song) => song.coverPath).nonNulls.firstOrNull,
    tracks: List.unmodifiable(songs),
  );
}

int _compareArtists(ArtistEntry a, ArtistEntry b) {
  // Desconocido al final; numeros y simbolos antes que las letras.
  int rank(ArtistEntry artist) => switch (artist.section) {
    null => 2,
    '#' => 0,
    _ => 1,
  };
  final byRank = rank(a).compareTo(rank(b));
  return byRank != 0 ? byRank : a.key.compareTo(b.key);
}

// Orden de discografia: por año, sin año despues y sin album al final.
int _compareAlbums(AlbumEntry a, AlbumEntry b) {
  if (a.isNamed != b.isNamed) return a.isNamed ? -1 : 1;
  final byYear = _missingLast(a.year, b.year);
  return byYear != 0 ? byYear : sortKey(a.name).compareTo(sortKey(b.name));
}

int _compareSongs(AudioTrack a, AudioTrack b) {
  // Sin etiqueta de disco se asume el primero.
  final byDisc = (a.discNumber ?? 1).compareTo(b.discNumber ?? 1);
  if (byDisc != 0) return byDisc;
  final byNumber = _missingLast(a.trackNumber, b.trackNumber);
  if (byNumber != 0) return byNumber;
  final byTitle = sortKey(a.title).compareTo(sortKey(b.title));
  return byTitle != 0 ? byTitle : a.id.compareTo(b.id);
}

int _missingLast(int? a, int? b) {
  if (a == null || b == null) {
    return a == b ? 0 : (a == null ? 1 : -1);
  }
  return a.compareTo(b);
}
