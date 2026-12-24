import 'package:path/path.dart' as p;

import '../services/device_media.dart';
import 'sort_key.dart';

/// A device folder that contains music.
class AudioFolder {
  final String path;
  final List<String> files;

  const AudioFolder(this.path, this.files);

  String get name => p.basename(path);
}

/// Ringtones, alarms and the like are left out.
List<AudioFolder> groupByFolder(List<DeviceAudio> audio) {
  final files = <String, List<String>>{};
  for (final file in audio.where((file) => file.isMusic)) {
    files.putIfAbsent(p.dirname(file.path), () => []).add(file.path);
  }

  return [
    for (final entry in files.entries) AudioFolder(entry.key, entry.value),
  ]..sort((a, b) {
    final byName = sortKey(a.name).compareTo(sortKey(b.name));
    return byName != 0 ? byName : a.path.compareTo(b.path);
  });
}
