class AudioTrack {
  final int id;
  final String title;
  final String filePath;
  final int durationMs;

  const AudioTrack({
    required this.id,
    required this.title,
    required this.filePath,
    this.durationMs = 0,
  });
}
