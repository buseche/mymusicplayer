import 'dart:io';

import 'package:crypto/crypto.dart';
import 'package:mymusicplayer/db/database_helper.dart';
import 'package:mymusicplayer/models/picked_audio.dart';
import 'package:mymusicplayer/services/library_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'fake_media.dart';

/// A temporary phone: shared storage in `device`, the app's own directories
/// beside it and a real database.
class LibrarySandbox {
  LibrarySandbox() : root = Directory.systemTemp.createTempSync('library') {
    for (final directory in [device, documents, cache]) {
      directory.createSync();
    }
    media.volumes = [device.path];
    // Un volumen montado nunca esta vacio.
    Directory('${device.path}/Android').createSync();
  }

  final Directory root;
  final media = FakeMedia();
  late final device = Directory('${root.path}/device');
  late final documents = Directory('${root.path}/documents');
  late final cache = Directory('${root.path}/cache');
  late final dbPath = '${root.path}/music.db';
  late final helper = DatabaseHelper(path: dbPath, factory: databaseFactoryFfi);
  late final library = LibraryService(
    database: helper,
    media: media,
    directories: () async =>
        LibraryDirectories(documents: documents.path, cache: cache.path),
  );

  Future<void> dispose() async {
    await helper.close();
    root.deleteSync(recursive: true);
  }

  File write(Directory base, String relative, List<int> bytes) =>
      File('${base.path}/$relative')
        ..createSync(recursive: true)
        ..writeAsBytesSync(bytes);

  File onDevice(String relative, List<int> bytes) =>
      write(device, relative, bytes);

  PickedAudioCandidate candidate(File file) =>
      PickedAudioCandidate.fromPath(file.path, createdAtMs: 5000);

  /// A row as the previous version left it: pointing at a private copy.
  Future<File> privateCopy(List<int> bytes, {String title = 'Tema'}) async {
    final hash = sha256.convert(bytes).toString();
    final copy = write(documents, 'tracks/$hash.mp3', bytes);
    await helper.insertTrack({
      'title': title,
      'source_title': title,
      'file_path': copy.path,
      'content_hash': hash,
      'created_at': 1,
    });
    return copy;
  }
}
