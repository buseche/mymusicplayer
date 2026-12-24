import 'dart:io';
import 'dart:isolate';

import 'package:crypto/crypto.dart';
import 'package:path/path.dart' as p;

import 'track_tags.dart';

/// What was read from a track when it entered the library.
class StoredTrack {
  final TrackTags tags;
  final String? coverPath;

  const StoredTrack(this.tags, this.coverPath);
}

// Hashing, copying and parsing run in background isolates so that large
// batches do not freeze the UI.

Future<TrackTags> readTagsInBackground(String path) =>
    Isolate.run(() => readTrackTags(File(path)));

Future<String> hashFile(String path) => Isolate.run(() => _hash(path));

/// Reads the tags of a file indexed where it is and keeps its cover.
Future<StoredTrack> indexTrack({
  required String path,
  required String hash,
  required String coversDirectory,
}) => Isolate.run(() {
  final tags = readTrackTags(File(path));
  return StoredTrack(tags, _saveCover(tags, coversDirectory, hash));
});

/// Copies [source] to [destination] and reads its tags. The source is left
/// untouched; the caller removes it once the database points at the copy.
Future<StoredTrack> storeTrack({
  required String source,
  required String destination,
  required String hash,
  required String coversDirectory,
}) => Isolate.run(() async {
  // A copy left by an interrupted run is only reused if it is complete.
  final target = File(destination);
  if (!target.existsSync() || await _hash(destination) != hash) {
    _writeDurably(destination, (tmp) => File(source).copySync(tmp.path));
  }

  final tags = readTrackTags(target);
  return StoredTrack(tags, _saveCover(tags, coversDirectory, hash));
});

Future<String> _hash(String path) async =>
    (await sha256.bind(File(path).openRead()).first).toString();

/// The destination appears only when fully written and flushed to disk.
void _writeDurably(String destination, void Function(File tmp) write) {
  final tmp = File('$destination.tmp');
  tmp.parent.createSync(recursive: true);
  try {
    write(tmp);
    tmp.openSync(mode: FileMode.append)
      ..flushSync()
      ..closeSync();
    tmp.renameSync(destination);
  } finally {
    if (tmp.existsSync()) tmp.deleteSync();
  }
}

String? _saveCover(TrackTags tags, String directory, String hash) {
  final bytes = tags.coverBytes;
  if (bytes == null) return null;

  final extension = switch (tags.coverMimeType) {
    'image/png' => '.png',
    'image/jpeg' || 'image/jpg' => '.jpg',
    _ => '.img',
  };
  final path = p.join(directory, '$hash$extension');
  try {
    _writeDurably(path, (tmp) => tmp.writeAsBytesSync(bytes));
    return path;
  } on FileSystemException {
    return null;
  }
}
