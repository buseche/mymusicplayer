/// A search result: enough to tell editions apart.
class ReleaseSummary {
  final String id;
  final String title;
  final String artist;
  final String? date;
  final String? country;
  final String? status;
  final String? disambiguation;
  final int trackCount;

  /// How well it answers the query, from 0 to 100.
  final int score;

  /// Compilation, live album and the like.
  final bool isSpecial;

  const ReleaseSummary({
    required this.id,
    required this.title,
    required this.artist,
    this.date,
    this.country,
    this.status,
    this.disambiguation,
    this.trackCount = 0,
    this.score = 0,
    this.isSpecial = false,
  });
}

class ReleaseTrack {
  final String title;
  final String artist;
  final int disc;
  final int number;
  final int? durationMs;

  const ReleaseTrack({
    required this.title,
    required this.artist,
    required this.disc,
    required this.number,
    this.durationMs,
  });
}

class Release {
  final String id;
  final String title;
  final String artist;

  /// Year the album first came out, not the year of this edition.
  final int? year;
  final List<ReleaseTrack> tracks;

  const Release({
    required this.id,
    required this.title,
    required this.artist,
    required this.tracks,
    this.year,
  });
}
