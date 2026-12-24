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
  late Directory cache;
  late Directory documents;
  late String dbPath;
  DatabaseHelper? helper;

  setUpAll(sqfliteFfiInit);
  setUp(() {
    root = Directory.systemTemp.createTempSync('library');
    cache = Directory('${root.path}/cache')..createSync();
    documents = Directory('${root.path}/documents')..createSync();
    dbPath = '${root.path}/music.db';
  });
  tearDown(() async {
    await helper?.close();
    helper = null;
    root.deleteSync(recursive: true);
  });

  LibraryService service() {
    helper ??= DatabaseHelper(path: dbPath, factory: databaseFactoryFfi);
    return LibraryService(
      database: helper!,
      directories: () async =>
          LibraryDirectories(documents: documents.path, cache: cache.path),
    );
  }

  File cached(String relative, List<int> bytes) =>
      File('${cache.path}/$relative')
        ..createSync(recursive: true)
        ..writeAsBytesSync(bytes);

  PickedAudioCandidate candidate(File file) => PickedAudioCandidate(
    title: file.uri.pathSegments.last.split('.').first,
    filePath: file.path,
    createdAtMs: 5000,
  );

  List<String> storedFiles() {
    final dir = Directory('${documents.path}/tracks');
    if (!dir.existsSync()) return [];
    return dir.listSync().map((f) => f.path).toList();
  }

  group('import', () {
    test('moves the picked copy to permanent storage with its tags', () async {
      final source = cached(
        '1/song.mp3',
        mp3Bytes(title: 'Tema', artist: 'Ana', album: 'Uno', cover: true),
      );
      final progress = <(int, int)>[];

      final result = await service().importFiles([
        candidate(source),
      ], onProgress: (done, total) => progress.add((done, total)));

      final track = (await helper!.getTracks()).single;
      expect(result.added, 1);
      expect(progress, [(0, 1), (1, 1)]);
      expect(track.title, 'Tema');
      expect(track.artist, 'Ana');
      expect(track.album, 'Uno');
      expect(track.durationMs, greaterThan(0));
      expect(track.filePath, startsWith('${documents.path}/tracks/'));
      expect(track.filePath, endsWith('.mp3'));
      expect(File(track.coverPath!).readAsBytesSync(), pngBytes);
      expect(source.existsSync(), isFalse);
    });

    test('falls back to the file name without tags', () async {
      final source = cached('1/Mi audio.aac', [0xFF, 0xF1, 0x50, 0x80, 0, 0]);

      await service().importFiles([candidate(source)]);

      expect((await helper!.getTracks()).single.title, 'Mi audio');
    });

    test('detects the same song picked again from another path', () async {
      final library = service();
      await library.importFiles([candidate(cached('1/song.mp3', mp3Bytes()))]);
      final again = cached('2/song.mp3', mp3Bytes());

      final result = await library.importFiles([candidate(again)]);

      expect(result.added, 0);
      expect(result.duplicates, 1);
      expect(await helper!.getTracks(), hasLength(1));
      expect(storedFiles(), hasLength(1));
      expect(again.existsSync(), isFalse);
    });

    test('keeps a source that is outside the cache', () async {
      final original = File('${root.path}/music.mp3')
        ..writeAsBytesSync(mp3Bytes());

      await service().importFiles([candidate(original)]);

      expect(original.existsSync(), isTrue);
    });

    test('a failing file does not stop the batch', () async {
      final good = cached('1/good.mp3', mp3Bytes());

      final result = await service().importFiles([
        candidate(File('${cache.path}/gone.mp3')),
        candidate(good),
      ]);

      expect(result.added, 1);
      expect(result.failed, 1);
    });
  });

  group('upgrade from v1', () {
    test('back-fills tags and moves the file', () async {
      final old = cached('file_picker/old.mp3', mp3Bytes(artist: 'Ana'));
      await createV1Database(dbPath, [old.path]);

      await service().upgradePendingTracks();

      final track = (await helper!.getTracks()).single;
      expect(track.title, 'old');
      expect(track.artist, 'Ana');
      expect(track.filePath, startsWith('${documents.path}/tracks/'));
      expect(File(track.filePath).existsSync(), isTrue);
      expect(old.existsSync(), isFalse);
      expect(await helper!.pendingTracks(), isEmpty);
    });

    test('deletes originals reached through a symlinked cache', () async {
      final old = cached('file_picker/old.mp3', mp3Bytes());
      final alias = Link('${root.path}/alias')..createSync(cache.path);
      await createV1Database(dbPath, ['${alias.path}/file_picker/old.mp3']);

      await service().upgradePendingTracks();

      expect(old.existsSync(), isFalse);
    });

    test('merges rows holding the same content', () async {
      final a = cached('a/song.mp3', mp3Bytes());
      final b = cached('b/song.mp3', mp3Bytes());
      await createV1Database(dbPath, [a.path, b.path]);

      await service().upgradePendingTracks();

      final track = (await helper!.getTracks()).single;
      expect(File(track.filePath).existsSync(), isTrue);
      expect(storedFiles(), [track.filePath]);
      expect(a.existsSync() || b.existsSync(), isFalse);
    });

    test('leaves a track with a missing file untouched', () async {
      final missing = '${cache.path}/gone.mp3';
      await createV1Database(dbPath, [missing]);
      final totals = <int>[];

      await service().upgradePendingTracks(
        onProgress: (_, total) => totals.add(total),
      );

      final track = (await helper!.getTracks()).single;
      expect(track.filePath, missing);
      expect(track.title, 'gone');
      expect(totals, isEmpty);
    });

    test('a failing track does not block the others', () async {
      // Exists on disk but cannot be read.
      final broken = '${cache.path}/broken.mp3';
      File(broken).writeAsBytesSync(mp3Bytes(seed: 1));
      final good = cached('good.mp3', mp3Bytes(seed: 2));
      await createV1Database(dbPath, [broken, good.path]);
      Process.runSync('chmod', ['000', broken]);
      addTearDown(() => Process.runSync('chmod', ['600', broken]));

      await service().upgradePendingTracks();

      final tracks = await helper!.getTracks();
      expect(tracks, hasLength(2));
      expect(tracks.map((t) => t.filePath), contains(broken));
      expect(await helper!.pendingTracks(), hasLength(1));
    });

    test('keeps the original when the database update fails', () async {
      final old = cached('old.mp3', mp3Bytes());
      await createV1Database(dbPath, [old.path]);
      final library = service();
      await (await helper!.database).execute('''
        CREATE TRIGGER fail_update BEFORE UPDATE ON tracks
        BEGIN SELECT RAISE(ABORT, 'simulated crash'); END
      ''');

      await library.upgradePendingTracks();

      expect(old.existsSync(), isTrue);
      expect((await helper!.getTracks()).single.filePath, old.path);
    });

    test('resumes after dying between the copy and the update', () async {
      final old = cached('old.mp3', mp3Bytes());
      await createV1Database(dbPath, [old.path]);
      final library = service();
      final db = await helper!.database;
      await db.execute('''
        CREATE TRIGGER fail_update BEFORE UPDATE ON tracks
        BEGIN SELECT RAISE(ABORT, 'simulated crash'); END
      ''');
      await library.upgradePendingTracks();
      // A half-written copy must be replaced, never trusted.
      File(storedFiles().single).writeAsBytesSync([1, 2, 3]);
      await db.execute('DROP TRIGGER fail_update');

      await library.upgradePendingTracks();

      final track = (await helper!.getTracks()).single;
      expect(File(track.filePath).readAsBytesSync(), mp3Bytes());
      expect(old.existsSync(), isFalse);
    });
  });
}
