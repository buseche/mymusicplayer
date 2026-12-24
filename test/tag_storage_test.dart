import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mymusicplayer/db/database_helper.dart';
import 'package:mymusicplayer/services/audio_picker_service.dart';
import 'package:mymusicplayer/services/library_service.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/audio_fixtures.dart';
import 'support/v1_database.dart';

void main() {
  late Directory root;
  late String dbPath;
  late DatabaseHelper helper;
  late LibraryService library;

  setUpAll(sqfliteFfiInit);
  setUp(() {
    root = Directory.systemTemp.createTempSync('tags');
    Directory('${root.path}/cache').createSync();
    dbPath = '${root.path}/music.db';
    helper = DatabaseHelper(path: dbPath, factory: databaseFactoryFfi);
    library = LibraryService(
      database: helper,
      directories: () async => LibraryDirectories(
        documents: '${root.path}/documents',
        cache: '${root.path}/cache',
      ),
    );
  });
  tearDown(() async {
    await helper.close();
    root.deleteSync(recursive: true);
  });

  PickedAudioCandidate picked(List<int> bytes, {String name = 'file'}) {
    final file = File('${root.path}/cache/$name.mp3')..writeAsBytesSync(bytes);
    return PickedAudioCandidate(
      title: name,
      filePath: file.path,
      createdAtMs: 1,
    );
  }

  const correction = {
    'title': 'Fixed',
    'artist': 'Right',
    'album': 'Good',
    'year': 1994,
    'track_number': 3,
    'disc_number': 2,
  };

  test('migrates v2 rows to v3, keeping and cleaning them', () async {
    final old = await databaseFactoryFfi.openDatabase(
      dbPath,
      options: OpenDatabaseOptions(
        version: 2,
        onCreate: (db, _) => db.execute('''
          CREATE TABLE tracks (
            id INTEGER PRIMARY KEY AUTOINCREMENT, title TEXT NOT NULL,
            file_path TEXT NOT NULL UNIQUE, duration_ms INTEGER DEFAULT 0,
            created_at INTEGER NOT NULL, artist TEXT, album TEXT,
            year INTEGER, track_number INTEGER, cover_path TEXT,
            content_hash TEXT)
        '''),
      ),
    );
    await old.insert('tracks', {
      'title': '\uFEFFSong',
      'file_path': '/a.mp3',
      'created_at': 1,
      'artist': 'Oasis - Topic',
      'album': '<unknown>',
      'year': 1994,
      'content_hash': 'h',
    });
    await old.close();

    final track = (await helper.getTracks()).single;

    expect(track.title, 'Song');
    expect(track.artist, 'Oasis');
    expect(track.album, isNull);
    expect(track.year, 1994);
    expect(track.discNumber, isNull);
    final row = (await (await helper.database).query('tracks')).single;
    expect(row['source_title'], 'Song');
    expect(row['content_hash'], 'h');
  });

  test('upgrades a v1 database straight to v3', () async {
    await createV1Database(dbPath, ['/cache/one.mp3']);

    expect((await helper.getTracks()).single.discNumber, isNull);
  });

  test('imports the disc number and clean tags', () async {
    await library.importFiles([
      picked(
        mp3Bytes(
          title: 'Song',
          artist: 'Ana - Topic',
          album: '<unknown>',
          disc: '2/2',
        ),
      ),
    ]);

    final track = (await library.getTracks()).single;
    expect(track.discNumber, 2);
    expect(track.artist, 'Ana');
    expect(track.album, isNull);
  });

  test('corrects only the database and survives a re-import', () async {
    final bytes = mp3Bytes(title: 'Old', artist: 'Wrong');
    await library.importFiles([picked(bytes)]);
    final track = (await library.getTracks()).single;

    await library.applyTags({track.id: correction});
    final again = await library.importFiles([picked(bytes)]);

    final fixed = (await library.getTracks()).single;
    expect(again.duplicates, 1);
    expect(fixed.title, 'Fixed');
    expect(fixed.discNumber, 2);
    expect(File(fixed.filePath).readAsBytesSync(), bytes);
  });

  test('restores the tags stored in the files', () async {
    await library.importFiles([
      picked(
        mp3Bytes(title: 'Old', artist: 'Wrong'),
        name: 'a',
      ),
      picked(mp3Bytes(seed: 1), name: 'My file'),
    ]);
    final tracks = await library.getTracks();
    await library.applyTags({for (final t in tracks) t.id: correction});

    final skipped = await library.restoreOriginalTags(
      await library.getTracks(),
    );

    final restored = await library.getTracks();
    expect(skipped, 0);
    expect(restored.map((t) => t.title), unorderedEquals(['Old', 'My file']));
    expect(restored.map((t) => t.album), [null, null]);
    expect(restored.map((t) => t.trackNumber), [null, null]);
    expect(restored.map((t) => t.discNumber), [null, null]);
  });

  test('keeps the correction when the file is gone', () async {
    await library.importFiles([picked(mp3Bytes(title: 'Old'))]);
    final track = (await library.getTracks()).single;
    await library.applyTags({track.id: correction});
    File(track.filePath).deleteSync();

    final skipped = await library.restoreOriginalTags(
      await library.getTracks(),
    );

    expect(skipped, 1);
    expect((await library.getTracks()).single.title, 'Fixed');
  });
}
