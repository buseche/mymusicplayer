import 'package:flutter_test/flutter_test.dart';
import 'package:mymusicplayer/models/artist_catalog.dart';
import 'package:mymusicplayer/models/audio_track.dart';

int _nextId = 0;

AudioTrack _track(
  String title, {
  String? artist,
  String? album,
  int? year,
  int? number,
  int? disc,
  String? cover,
}) => AudioTrack(
  id: ++_nextId,
  title: title,
  filePath: '/$_nextId',
  artist: artist,
  album: album,
  year: year,
  trackNumber: number,
  discNumber: disc,
  coverPath: cover,
);

void main() {
  List<String> names(List<AudioTrack> tracks) => [
    for (final artist in buildArtistCatalog(tracks)) artist.name,
  ];

  test('sorts artists ignoring case and accents, with ñ after n', () {
    final tracks = [
      for (final artist in [
        'zoé',
        'Ñejo',
        'Nz',
        'Éxodo',
        'beto',
        'Enjambre',
        '2Pac',
        'Álvaro',
        'Ozuna',
      ])
        _track('t', artist: artist),
    ];

    expect(names(tracks), [
      '2Pac',
      'Álvaro',
      'beto',
      'Enjambre',
      'Éxodo',
      'Nz',
      'Ñejo',
      'Ozuna',
      'zoé',
    ]);
    expect(
      [for (final artist in buildArtistCatalog(tracks)) artist.section],
      ['#', 'A', 'B', 'E', 'E', 'N', 'Ñ', 'O', 'Z'],
    );
  });

  test('groups spellings that differ in case, accents or spacing', () {
    final catalog = buildArtistCatalog([
      _track('a', artist: 'Café Tacvba'),
      _track('b', artist: 'cafe  tacvba '),
      _track('c', artist: 'Cafe\u0301 Tacvba'),
      _track('d', artist: 'Café Tacvba'),
    ]);

    expect(catalog.single.name, 'Café Tacvba');
    expect(catalog.single.songCount, 4);
  });

  test('keeps collaborations and slashes as stored', () {
    expect(
      names([
        _track('a', artist: 'AC/DC'),
        _track('b', artist: 'Ana/Beto'),
        _track('c', artist: 'Ana'),
      ]),
      ['AC/DC', 'Ana', 'Ana/Beto'],
    );
  });

  test('lists unknown artists last, without a section letter', () {
    final catalog = buildArtistCatalog([
      _track('a'),
      _track('b', artist: '  '),
      _track('c', artist: 'Zoé'),
    ]);

    expect([for (final a in catalog) a.name], ['Zoé', unknownArtistName]);
    expect(catalog.last.songCount, 2);
    expect(catalog.last.section, isNull);
  });

  test('orders albums by year and songs by number then title', () {
    final artist = buildArtistCatalog([
      _track('suelta', artist: 'Ana'),
      _track('sin año', artist: 'Ana', album: 'Demo'),
      _track('b', artist: 'Ana', album: 'Nuevo', year: 2010),
      _track('Zeta', artist: 'Ana', album: 'Viejo', year: 1999),
      _track('árbol', artist: 'Ana', album: 'viejo'),
      _track('dos', artist: 'Ana', album: 'Viejo', number: 2, cover: '/c.jpg'),
      _track('uno', artist: 'Ana', album: 'Viejo', number: 1),
    ]).single;

    expect(
      [for (final album in artist.albums) album.name],
      ['Viejo', 'Nuevo', 'Demo', unknownAlbumName],
    );
    final first = artist.albums.first;
    expect(first.year, 1999);
    expect(first.coverPath, '/c.jpg');
    expect(
      [for (final track in first.tracks) track.title],
      ['uno', 'dos', 'árbol', 'Zeta'],
    );
    expect(artist.namedAlbumCount, 3);
    expect(artist.songCount, 7);
    expect(artist.tracks.first.title, 'uno');
    expect(artist.tracks.last.title, 'suelta');
  });

  test('selects the songs of one artist in displayed order', () {
    final library = [
      _track('dos', artist: 'ána', album: 'x', number: 2),
      _track('otra', artist: 'Beto'),
      _track('uno', artist: 'Ana', album: 'x', number: 1),
      _track('nadie'),
    ];
    final key = buildArtistCatalog(library).first.key;

    expect(
      [for (final track in tracksOfArtist(library, key)) track.title],
      ['uno', 'dos'],
    );
    expect(tracksOfArtist(library, 'missing'), isEmpty);
  });

  test('orders an album by disc and then track', () {
    final catalog = buildArtistCatalog([
      _track('d2t1', artist: 'a', album: 'x', disc: 2, number: 1),
      _track('d1t2', artist: 'a', album: 'x', disc: 1, number: 2),
      // Files without a disc tag belong to the first one.
      _track('d1t1', artist: 'a', album: 'x', number: 1),
    ]);

    expect(catalog.single.tracks.map((t) => t.title), ['d1t1', 'd1t2', 'd2t1']);
  });
}
