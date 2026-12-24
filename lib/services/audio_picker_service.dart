import 'package:file_picker/file_picker.dart';
import 'package:path/path.dart' as p;

class PickedAudioCandidate {
  final String title;
  final String filePath;
  final int createdAtMs;

  const PickedAudioCandidate({
    required this.title,
    required this.filePath,
    required this.createdAtMs,
  });
}

class AudioPickerService {
  static const List<String> _audioExtensions = [
    'mp3',
    'm4a',
    'aac',
    'wav',
    'ogg',
    'flac',
    'opus',
  ];

  Future<List<PickedAudioCandidate>> pickAudioFiles() async {
    final files = await FilePicker.pickFiles(
      type: FileType.custom,
      allowedExtensions: _audioExtensions,
    );

    final now = DateTime.now().millisecondsSinceEpoch;
    final candidates = <PickedAudioCandidate>[];

    for (final file in files) {
      final path = file.path;
      if (path == null || path.isEmpty) continue;

      final rawName = p.basenameWithoutExtension(path);
      final title = rawName.trim().isEmpty ? 'Audio sin título' : rawName;

      candidates.add(
        PickedAudioCandidate(
          title: title,
          filePath: path,
          createdAtMs: now,
        ),
      );
    }

    return candidates;
  }
}