import 'dart:math';

import 'audio_track.dart';
import 'release.dart';
import 'tag_cleanup.dart';

enum MatchConfidence { confident, uncertain }

class TagValues {
  final String title;
  final String artist;
  final String album;
  final int? year;
  final int trackNumber;
  final int discNumber;

  const TagValues({
    required this.title,
    required this.artist,
    required this.album,
    required this.trackNumber,
    required this.discNumber,
    this.year,
  });

  Map<String, Object?> toColumns() => {
    'title': title,
    'artist': artist,
    'album': album,
    // Sin año en la base de datos remota se conserva el del archivo.
    'year': ?year,
    'track_number': trackNumber,
    'disc_number': discNumber,
  };
}

/// What a release says about one local track; [proposed] is null if nothing.
class TrackProposal {
  final AudioTrack track;
  final TagValues? proposed;
  final MatchConfidence? confidence;

  const TrackProposal(this.track, {this.proposed, this.confidence});

  bool get changes {
    final tags = proposed;
    return tags != null &&
        (tags.title != track.title ||
            tags.artist != track.artist ||
            tags.album != track.album ||
            (tags.year != null && tags.year != track.year) ||
            tags.trackNumber != track.trackNumber ||
            tags.discNumber != track.discNumber);
  }
}

const _closeMs = 7000;
const _farMs = 30000;
const _typoSimilarity = 0.85;
const _weakScore = 75;

class _Candidate {
  final int local;
  final ReleaseTrack song;
  final MatchConfidence confidence;
  final double similarity;
  final int gapMs;

  _Candidate(
    this.local,
    this.song,
    this.confidence,
    this.similarity,
    this.gapMs,
  );

  int compareTo(_Candidate other) {
    for (final result in [
      confidence.index.compareTo(other.confidence.index),
      other.similarity.compareTo(similarity),
      // Los discos extra repiten canciones con segundos de diferencia.
      (gapMs > 2000 ? 1 : 0).compareTo(other.gapMs > 2000 ? 1 : 0),
      song.disc.compareTo(other.song.disc),
      song.number.compareTo(other.song.number),
      gapMs.compareTo(other.gapMs),
    ]) {
      if (result != 0) return result;
    }
    return local.compareTo(other.local);
  }
}

/// One proposal per track, in the given order; each release track is used once.
List<TrackProposal> proposeTags(List<AudioTrack> tracks, Release release) {
  final candidates = [
    for (var i = 0; i < tracks.length; i++)
      for (final song in release.tracks) ?_compare(i, tracks[i], song, release),
  ]..sort((a, b) => a.compareTo(b));

  final chosen = <int, _Candidate>{};
  final used = <ReleaseTrack>{};
  for (final candidate in candidates) {
    if (chosen.containsKey(candidate.local) || used.contains(candidate.song)) {
      continue;
    }
    chosen[candidate.local] = candidate;
    used.add(candidate.song);
  }

  return [
    for (var i = 0; i < tracks.length; i++)
      if (chosen[i] case final match?)
        TrackProposal(
          tracks[i],
          confidence: match.confidence,
          proposed: _values(match.song, release),
        )
      else
        TrackProposal(tracks[i]),
  ];
}

_Candidate? _compare(
  int index,
  AudioTrack track,
  ReleaseTrack song,
  Release release,
) {
  final similarity = _titleSimilarity(track, song.title);
  if (similarity < _typoSimilarity) return null;

  final length = song.durationMs;
  final known = length != null && track.durationMs > 0;
  final gap = known ? (length - track.durationMs).abs() : _farMs;
  if (gap > _farMs) return null;

  final artist = track.artist;
  final otherArtist =
      artist != null &&
      !sameArtist(artist, song.artist) &&
      !sameArtist(artist, release.artist);
  final sure = similarity == 1 && known && gap <= _closeMs && !otherArtist;
  // Un titulo solo parecido necesita que la duracion lo respalde.
  if (similarity < 1 && gap > _closeMs) return null;

  return _Candidate(
    index,
    song,
    sure ? MatchConfidence.confident : MatchConfidence.uncertain,
    similarity,
    gap,
  );
}

double _titleSimilarity(AudioTrack track, String title) {
  final wanted = matchKey(title);
  // Titulos sacados del nombre del archivo: "03 - Tema", "Artista - Tema".
  var bare = track.title.replaceFirst(RegExp(r'^\s*\d{1,3}\s*[-._)]\s+'), '');
  final artist = track.artist;
  if (artist != null &&
      bare.toLowerCase().startsWith('${artist.toLowerCase()} - ')) {
    bare = bare.substring(artist.length + 3);
  }

  return [
    track.title,
    bare,
  ].map((own) => _similarity(matchKey(own), wanted)).reduce(max);
}

double _similarity(String a, String b) {
  if (a == b) return a.isEmpty ? 0 : 1;

  var previous = List<int>.generate(b.length + 1, (i) => i);
  for (var i = 1; i <= a.length; i++) {
    final current = [i, ...List<int>.filled(b.length, 0)];
    for (var j = 1; j <= b.length; j++) {
      current[j] = min(
        min(current[j - 1] + 1, previous[j] + 1),
        previous[j - 1] + (a[i - 1] == b[j - 1] ? 0 : 1),
      );
    }
    previous = current;
  }
  return 1 - previous.last / max(a.length, b.length);
}

TagValues _values(ReleaseTrack song, Release release) {
  // Un invitado partiria el album entre varios artistas del indice.
  final onlyAddsGuests = matchKey(
    firstArtist(song.artist),
  ).startsWith(matchKey(release.artist));

  return TagValues(
    title: song.title,
    artist: onlyAddsGuests ? release.artist : song.artist,
    album: release.title,
    year: release.year,
    trackNumber: song.number,
    discNumber: song.disc,
  );
}

/// Most likely edition of an album of which [localCount] songs are owned.
List<ReleaseSummary> rankReleases(
  List<ReleaseSummary> releases,
  int localCount,
) {
  int sizeGap(ReleaseSummary release) {
    final extra = release.trackCount - localCount;
    // A una edicion mas corta le faltan canciones que si tenemos.
    return extra >= 0 ? extra : 100 - extra;
  }

  int flag(bool penalised) => penalised ? 1 : 0;

  return [...releases]..sort((a, b) {
    for (final result in [
      flag(a.score < _weakScore).compareTo(flag(b.score < _weakScore)),
      flag(a.status != 'Official').compareTo(flag(b.status != 'Official')),
      flag(a.isSpecial).compareTo(flag(b.isSpecial)),
      sizeGap(a).compareTo(sizeGap(b)),
      (a.date ?? '9999').compareTo(b.date ?? '9999'),
      b.score.compareTo(a.score),
    ]) {
      if (result != 0) return result;
    }
    return a.id.compareTo(b.id);
  });
}
