import 'package:path/path.dart' as p;

/// A file the user chose to add to the library.
class PickedAudioCandidate {
  final String title;
  final String filePath;
  final int createdAtMs;

  const PickedAudioCandidate({
    required this.title,
    required this.filePath,
    required this.createdAtMs,
  });

  factory PickedAudioCandidate.fromPath(
    String path, {
    required int createdAtMs,
  }) {
    final name = p.basenameWithoutExtension(path);
    return PickedAudioCandidate(
      title: name.trim().isEmpty ? 'Audio sin título' : name,
      filePath: path,
      createdAtMs: createdAtMs,
    );
  }
}
