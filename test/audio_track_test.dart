import 'package:flutter_test/flutter_test.dart';
import 'package:mymusicplayer/models/audio_track.dart';
import 'package:mymusicplayer/services/audio_player_service.dart';

AudioTrack _track(int id, {String? artist, String? album, int? year}) =>
    AudioTrack(
      id: id,
      title: 't$id',
      filePath: '/$id.mp3',
      artist: artist,
      album: album,
      year: year,
    );

void main() {
  test('joins the present parts of the subtitle', () {
    expect(
      _track(1, artist: 'Ana', album: 'Uno', year: 2001).subtitle,
      'Ana · Uno · 2001',
    );
    expect(_track(1, album: 'Uno').subtitle, 'Uno');
    expect(_track(1, artist: 'Ana', year: 2001).subtitle, 'Ana · 2001');
    expect(_track(1).subtitle, isEmpty);
  });

  test('keeps the current track when the playlist changes', () {
    final before = [_track(1), _track(2)];
    final after = [_track(3), _track(1), _track(2)];

    expect(remapIndex(before, 1, after), 2);
    expect(remapIndex(before, 0, [_track(2)]), isNull);
    expect(remapIndex(before, null, after), isNull);
  });
}
