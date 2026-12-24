import 'package:flutter_test/flutter_test.dart';
import 'package:mymusicplayer/models/tag_cleanup.dart';

void main() {
  test('removes BOMs, placeholders and blanks', () {
    expect(cleanTag('\uFEFFSupersonic'), 'Supersonic');
    expect(cleanTag('<unknown>'), isNull);
    expect(cleanTag('  \u0000 '), isNull);
    expect(cleanTag(null), isNull);
  });

  test('removes the YouTube topic suffix from artists only', () {
    expect(cleanArtist('\uFEFFOasis - Topic'), 'Oasis');
    expect(cleanArtist('Topic'), 'Topic');
    expect(cleanTag('Off - Topic'), 'Off - Topic');
  });

  test('strips edition noise for searching', () {
    expect(
      searchAlbum('Definitely Maybe (Deluxe Remastered Edition)'),
      'Definitely Maybe',
    );
    expect(searchAlbum('Abbey Road [2019 Remaster]'), 'Abbey Road');
    expect(searchAlbum('Weezer (Blue Album)'), 'Weezer (Blue Album)');
    expect(searchTitle('Supersonic - Remastered'), 'Supersonic');
    expect(searchTitle('Help! - 2009 Remaster'), 'Help!');
    expect(searchTitle('Song (feat. Someone)'), 'Song');
    expect(searchTitle('Song (Live)'), 'Song (Live)');
  });

  test('compares titles ignoring punctuation and typography', () {
    expect(matchKey('Rock ’n’ Roll Star'), matchKey("Rock 'n' Roll Star"));
    expect(
      matchKey('Cigarettes & Alcohol - Remastered'),
      matchKey('cigarettes and alcohol'),
    );
  });

  test('recognises an artist among collaborators', () {
    expect(firstArtist('Ana/Beto'), 'Ana');
    expect(sameArtist('Ana/Beto', 'Ana'), isTrue);
    expect(sameArtist('AC/DC', 'AC/DC'), isTrue);
    expect(sameArtist('The Beatles', 'Beatles'), isTrue);
    expect(sameArtist('Oasis', 'Blur'), isFalse);
  });
}
