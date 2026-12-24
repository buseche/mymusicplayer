import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mymusicplayer/services/track_tags.dart';

import 'support/audio_fixtures.dart';

void main() {
  late Directory dir;

  setUp(() => dir = Directory.systemTemp.createTempSync('tags'));
  tearDown(() => dir.deleteSync(recursive: true));

  File write(String name, List<int> bytes) =>
      File('${dir.path}/$name')..writeAsBytesSync(bytes);

  test('reads the tags and the embedded cover', () {
    final tags = readTrackTags(
      write(
        'a.mp3',
        mp3Bytes(
          title: 'Canción',
          artist: 'Cantante',
          album: 'Disco',
          year: '1999',
          track: '7/12',
          cover: true,
        ),
      ),
    );

    expect(tags.title, 'Canción');
    expect(tags.artist, 'Cantante');
    expect(tags.album, 'Disco');
    expect(tags.year, 1999);
    expect(tags.trackNumber, 7);
    expect(tags.durationMs, greaterThan(500));
    expect(tags.coverBytes, pngBytes);
    expect(tags.coverMimeType, 'image/png');
  });

  test('prefers the track artist over the album artist', () {
    final tags = readTrackTags(
      write('a.mp3', mp3Bytes(artist: 'Solista', albumArtist: 'Varios')),
    );

    expect(tags.artist, 'Solista');
  });

  test('leaves missing tags empty', () {
    final tags = readTrackTags(write('a.mp3', mp3Bytes()));

    expect(tags.title, isNull);
    expect(tags.artist, isNull);
    expect(tags.album, isNull);
    expect(tags.year, isNull);
    expect(tags.coverBytes, isNull);
  });

  test('never throws on unreadable files', () {
    final files = [
      write('raw.aac', [0xFF, 0xF1, 0x50, 0x80, 0x00, 0x1F, 0xFC, 0, 0, 0]),
      write('junk.mp3', List<int>.filled(300, 7)),
      write('cut.mp3', 'ID3\u0003\u0000\u0000\u007f\u007f'.codeUnits),
      write('empty.flac', []),
      File('${dir.path}/missing.mp3'),
    ];

    for (final file in files) {
      expect(readTrackTags(file).title, isNull, reason: file.path);
    }
  });
}
