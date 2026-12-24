class AudioTrack {
  final int id;
  final String title;
  final String filePath;
  final int durationMs;
  final String? artist;
  final String? album;
  final int? year;
  final int? trackNumber;
  final int? discNumber;
  final String? coverPath;
  final String? contentHash;

  const AudioTrack({
    required this.id,
    required this.title,
    required this.filePath,
    this.durationMs = 0,
    this.artist,
    this.album,
    this.year,
    this.trackNumber,
    this.discNumber,
    this.coverPath,
    this.contentHash,
  });

  String get subtitle => [artist, album, year?.toString()].nonNulls.join(' · ');
}
