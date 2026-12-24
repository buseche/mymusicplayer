import 'package:flutter_test/flutter_test.dart';
import 'package:mymusicplayer/models/audio_track.dart';
import 'package:mymusicplayer/models/release.dart';
import 'package:mymusicplayer/models/tag_matcher.dart';

ReleaseTrack song(
  String title,
  int number, {
  int disc = 1,
  int? seconds = 200,
  String artist = 'Oasis',
}) => ReleaseTrack(
  title: title,
  artist: artist,
  disc: disc,
  number: number,
  durationMs: seconds == null ? null : seconds * 1000,
);

AudioTrack local(
  int id,
  String title, {
  int seconds = 200,
  String? artist = 'Oasis',
}) => AudioTrack(
  id: id,
  title: title,
  artist: artist,
  album: 'Dirty',
  filePath: '/$id',
  durationMs: seconds * 1000,
);

Release release(List<ReleaseTrack> tracks) => Release(
  id: 'r',
  title: 'Definitely Maybe',
  artist: 'Oasis',
  year: 1994,
  tracks: tracks,
);

ReleaseSummary summary(
  String id, {
  int tracks = 11,
  String? date = '1994',
  String? status = 'Official',
  bool special = false,
  int score = 100,
}) => ReleaseSummary(
  id: id,
  title: 'T',
  artist: 'A',
  trackCount: tracks,
  date: date,
  status: status,
  isSpecial: special,
  score: score,
);

void main() {
  test('matches by title and duration', () {
    final proposals = proposeTags([
      local(1, 'Shakermaker - Remastered', seconds: 308),
    ], release([song('Shakermaker', 2, seconds: 309)]));

    final proposal = proposals.single;
    expect(proposal.confidence, MatchConfidence.confident);
    expect(proposal.proposed!.title, 'Shakermaker');
    expect(proposal.proposed!.album, 'Definitely Maybe');
    expect(proposal.proposed!.year, 1994);
    expect(proposal.proposed!.trackNumber, 2);
    expect(proposal.proposed!.discNumber, 1);
  });

  test('a different or unknown duration is only an uncertain match', () {
    final proposals = proposeTags([
      local(1, 'Columbia', seconds: 220),
      local(2, 'Slide Away', seconds: 0),
    ], release([song('Columbia', 1), song('Slide Away', 2)]));

    expect(proposals.map((p) => p.confidence), [
      MatchConfidence.uncertain,
      MatchConfidence.uncertain,
    ]);
  });

  test('leaves unrelated or far off tracks unmatched', () {
    final proposals = proposeTags([
      local(1, 'Wonderwall'),
      local(2, 'Columbia', seconds: 400),
    ], release([song('Columbia', 1)]));

    expect(proposals.map((p) => p.proposed), [null, null]);
  });

  test('a small typo is uncertain', () {
    final proposals = proposeTags([
      local(1, 'Shakermakr'),
    ], release([song('Shakermaker', 1)]));

    expect(proposals.single.confidence, MatchConfidence.uncertain);
  });

  test('a release by another artist is never a confident match', () {
    final proposals = proposeTags([
      local(1, 'Live Forever', artist: 'Blur'),
    ], release([song('Live Forever', 1)]));

    expect(proposals.single.confidence, MatchConfidence.uncertain);
  });

  test('uses each release track once, preferring the first disc', () {
    final proposals = proposeTags(
      [local(1, 'Columbia'), local(2, 'Columbia')],
      release([
        song('Columbia', 5, disc: 2, seconds: 200),
        song('Columbia', 5, seconds: 201),
        song('Other', 6),
      ]),
    );

    expect(proposals.map((p) => p.proposed!.discNumber), [1, 2]);
  });

  test('keeps the album artist when a track only adds guests', () {
    final proposals = proposeTags(
      [local(1, 'A'), local(2, 'B')],
      release([
        song('A', 1, artist: 'Oasis feat. Someone'),
        song('B', 2, artist: 'Guest'),
      ]),
    );

    expect(proposals.map((p) => p.proposed!.artist), ['Oasis', 'Guest']);
  });

  test('ranks official releases sized like the local album first', () {
    final ranked = rankReleases([
      summary('deluxe', tracks: 44),
      summary('late', date: '2006'),
      summary('bootleg', status: 'Bootleg'),
      summary('live', special: true),
      summary('original'),
      summary('single', tracks: 2),
      summary('weak', score: 40),
    ], 11);

    expect(ranked.first.id, 'original');
    expect(ranked[1].id, 'late');
    expect(ranked[2].id, 'deluxe');
    expect(ranked.last.id, 'weak');
  });

  test('the edition size outweighs small differences in search score', () {
    // Real search scores: 100 for one standard edition, 84 for every deluxe.
    final ranked = rankReleases([
      summary('standard', tracks: 12),
      summary('deluxe', tracks: 16, score: 84),
    ], 16);

    expect(ranked.first.id, 'deluxe');
  });
}
