import 'package:flutter_test/flutter_test.dart';
import 'package:mymusicplayer/models/audio_track.dart';
import 'package:mymusicplayer/models/library_search.dart';

const _library = [
  AudioTrack(
    id: 1,
    title: 'Canción del Niño',
    artist: 'Ána Belén',
    album: 'Días',
    filePath: '/1',
  ),
  AudioTrack(
    id: 2,
    title: 'Otra',
    artist: 'Beto',
    album: 'Noches',
    filePath: '/2',
  ),
  AudioTrack(id: 3, title: 'Suelta', filePath: '/3'),
];

void main() {
  final index = SearchIndex(_library);

  List<String> songs(String query) => [
    for (final match in index.search(query).songs) match.track.title,
  ];

  test('ignores case, accents and matches parts of words', () {
    expect(songs('CANCION'), ['Canción del Niño']);
    expect(songs('anci'), ['Canción del Niño']);
    expect(songs('nino'), ['Canción del Niño']);
    expect(songs('niño'), ['Canción del Niño']);
    expect(songs('dias'), ['Canción del Niño']);
  });

  test('every word must match title, artist or album of a song', () {
    expect(songs('  belen   cancion dias '), ['Canción del Niño']);
    expect(songs('belen otra'), isEmpty);
  });

  test('song matches carry their position in the library', () {
    expect([for (final m in index.search('a').songs) m.position], [0, 1, 2]);
    expect(index.search('otra').songs.single.position, 1);
  });

  test('artists and albums match by their own name', () {
    final results = index.search('an belen');
    expect([for (final a in results.artists) a.name], ['Ána Belén']);
    expect(results.albums, isEmpty);

    final album = index.search('noch').albums.single;
    expect(album.album.name, 'Noches');
    expect(album.artist.name, 'Beto');
  });

  test('placeholder artist and album names are not results', () {
    expect(index.search('desconocido').isEmpty, isTrue);
    expect(index.search('sin album').isEmpty, isTrue);
  });

  test('a blank query matches nothing', () {
    expect(index.search('   ').isEmpty, isTrue);
  });
}
