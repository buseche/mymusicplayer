import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mymusicplayer/services/track_storage.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/audio_fixtures.dart';
import 'support/library_sandbox.dart';
import 'support/v1_database.dart';

void main() {
  late LibrarySandbox box;

  setUpAll(sqfliteFfiInit);
  setUp(() => box = LibrarySandbox());
  tearDown(() => box.dispose());

  List<String> storedFiles() {
    final dir = Directory('${box.documents.path}/tracks');
    if (!dir.existsSync()) return [];
    return dir.listSync().map((f) => f.path).toList();
  }

  group('import', () {
    test('indexes the original file in place with its tags', () async {
      final source = box.onDevice(
        'Music/song.mp3',
        mp3Bytes(title: 'Tema', artist: 'Ana', album: 'Uno', cover: true),
      );
      final progress = <(int, int)>[];

      final result = await box.library.importFiles([
        box.candidate(source),
      ], onProgress: (done, total) => progress.add((done, total)));

      final track = (await box.helper.getTracks()).single;
      expect(result.added, 1);
      expect(progress, [(0, 1), (1, 1)]);
      expect(track.title, 'Tema');
      expect(track.artist, 'Ana');
      expect(track.album, 'Uno');
      expect(track.durationMs, greaterThan(0));
      expect(track.filePath, source.path);
      expect(File(track.coverPath!).readAsBytesSync(), pngBytes);
      expect(source.existsSync(), isTrue);
      expect(storedFiles(), isEmpty);
    });

    test('falls back to the file name without tags', () async {
      final source = box.onDevice('Mi audio.aac', [
        0xFF,
        0xF1,
        0x50,
        0x80,
        0,
        0,
      ]);

      await box.library.importFiles([box.candidate(source)]);

      expect((await box.helper.getTracks()).single.title, 'Mi audio');
    });

    Future<int> importCorrected(File source) async {
      await box.library.importFiles([box.candidate(source)]);
      final id = (await box.helper.getTracks()).single.id;
      await box.library.applyTags({
        id: {'title': 'Fixed'},
      });
      return id;
    }

    test('adding the same file again keeps the correction', () async {
      final source = box.onDevice('song.mp3', mp3Bytes(title: 'Old'));
      final id = await importCorrected(source);

      final result = await box.library.importFiles([box.candidate(source)]);

      final track = (await box.helper.getTracks()).single;
      expect(result.duplicates, 1);
      expect((track.id, track.title), (id, 'Fixed'));
    });

    test('a second original with the same content adds nothing', () async {
      final first = box.onDevice('a/song.mp3', mp3Bytes());
      await importCorrected(first);
      final second = box.onDevice('b/song.mp3', mp3Bytes());

      final result = await box.library.importFiles([box.candidate(second)]);

      expect(result.duplicates, 1);
      expect((await box.helper.getTracks()).single.filePath, first.path);
      expect(second.existsSync(), isTrue);
    });

    test('follows a moved file, keeping id and correction', () async {
      final first = box.onDevice('a/song.mp3', mp3Bytes());
      final id = await importCorrected(first);
      final moved = first.renameSync('${box.device.path}/song.mp3');

      await box.library.importFiles([box.candidate(moved)]);

      final track = (await box.helper.getTracks()).single;
      expect((track.id, track.title), (id, 'Fixed'));
      expect(track.filePath, moved.path);
    });

    test('replaces a private copy with the original', () async {
      final copy = await box.privateCopy(mp3Bytes(), title: 'Fixed');
      final original = box.onDevice('song.mp3', mp3Bytes());

      final result = await box.library.importFiles([box.candidate(original)]);

      final track = (await box.helper.getTracks()).single;
      expect(result.duplicates, 1);
      expect((track.title, track.filePath), ('Fixed', original.path));
      expect(copy.existsSync(), isFalse);
    });

    test('a file changed in place updates its own row', () async {
      final source = box.onDevice('song.mp3', mp3Bytes(seed: 1));
      final id = await importCorrected(source);
      final before = (await box.helper.getTracks()).single.contentHash;
      source.writeAsBytesSync(mp3Bytes(seed: 2));

      await box.library.importFiles([box.candidate(source)]);

      final track = (await box.helper.getTracks()).single;
      expect((track.id, track.title), (id, 'Fixed'));
      expect(track.contentHash, isNot(before));
    });

    test('a file overwritten with another song leaves one row', () async {
      final a = box.onDevice('a.mp3', mp3Bytes(title: 'A', seed: 1));
      final b = box.onDevice('b.mp3', mp3Bytes(title: 'B', seed: 2));
      await box.library.importFiles([box.candidate(a), box.candidate(b)]);
      a.writeAsBytesSync(b.readAsBytesSync());

      await box.library.importFiles([box.candidate(a)]);

      final track = (await box.helper.getTracks()).single;
      expect((track.title, track.filePath), ('B', b.path));
      expect(a.existsSync(), isTrue);
    });

    test('a failing file does not stop the batch', () async {
      final good = box.onDevice('good.mp3', mp3Bytes());

      final result = await box.library.importFiles([
        box.candidate(File('${box.device.path}/gone.mp3')),
        box.candidate(good),
      ]);

      expect(result.added, 1);
      expect(result.failed, 1);
    });
  });

  test('restoring skips a file that cannot be read', () async {
    final source = box.onDevice('song.mp3', mp3Bytes(title: 'Old'));
    await box.library.importFiles([box.candidate(source)]);
    final id = (await box.helper.getTracks()).single.id;
    await box.library.applyTags({
      id: {'title': 'Fixed', 'artist': 'Right'},
    });
    Process.runSync('chmod', ['000', source.path]);
    addTearDown(() => Process.runSync('chmod', ['600', source.path]));

    final skipped = await box.library.restoreOriginalTags(
      await box.helper.getTracks(),
    );

    expect(skipped, 1);
    expect((await box.helper.getTracks()).single.artist, 'Right');
  });

  group('upgrade from v1', () {
    File cached(String relative, List<int> bytes) =>
        box.write(box.cache, relative, bytes);

    test('back-fills tags and moves the file', () async {
      final old = cached('file_picker/old.mp3', mp3Bytes(artist: 'Ana'));
      await createV1Database(box.dbPath, [old.path]);

      await box.library.upgradePendingTracks();

      final track = (await box.helper.getTracks()).single;
      expect(track.title, 'old');
      expect(track.artist, 'Ana');
      expect(track.filePath, startsWith('${box.documents.path}/tracks/'));
      expect(File(track.filePath).existsSync(), isTrue);
      expect(old.existsSync(), isFalse);
      expect(await box.helper.pendingTracks(), isEmpty);
    });

    test('deletes originals reached through a symlinked cache', () async {
      final old = cached('file_picker/old.mp3', mp3Bytes());
      final alias = Link('${box.root.path}/alias')..createSync(box.cache.path);
      await createV1Database(box.dbPath, ['${alias.path}/file_picker/old.mp3']);

      await box.library.upgradePendingTracks();

      expect(old.existsSync(), isFalse);
    });

    test('keeps a source that is outside the cache', () async {
      final original = box.onDevice('music.mp3', mp3Bytes());
      await createV1Database(box.dbPath, [original.path]);

      await box.library.upgradePendingTracks();

      expect(original.existsSync(), isTrue);
    });

    test('merges rows holding the same content', () async {
      final a = cached('a/song.mp3', mp3Bytes());
      final b = cached('b/song.mp3', mp3Bytes());
      await createV1Database(box.dbPath, [a.path, b.path]);

      await box.library.upgradePendingTracks();

      final track = (await box.helper.getTracks()).single;
      expect(File(track.filePath).existsSync(), isTrue);
      expect(storedFiles(), [track.filePath]);
      expect(a.existsSync() || b.existsSync(), isFalse);
    });

    test('never writes over an original holding a twin', () async {
      final old = cached('old.mp3', mp3Bytes());
      await createV1Database(box.dbPath, [old.path]);
      final gone = '${box.device.path}/gone.mp3';
      await box.helper.insertTrack({
        'title': 'Twin',
        'file_path': gone,
        'content_hash': await hashFile(old.path),
        'created_at': 1,
      });

      await box.library.upgradePendingTracks();

      final track = (await box.helper.getTracks()).single;
      expect(track.title, 'Twin');
      expect(track.filePath, startsWith('${box.documents.path}/tracks/'));
      expect(File(gone).existsSync(), isFalse);
    });

    test('leaves a track with a missing file untouched', () async {
      final missing = '${box.cache.path}/gone.mp3';
      await createV1Database(box.dbPath, [missing]);
      final totals = <int>[];

      await box.library.upgradePendingTracks(
        onProgress: (_, total) => totals.add(total),
      );

      final track = (await box.helper.getTracks()).single;
      expect(track.filePath, missing);
      expect(track.title, 'gone');
      expect(totals, isEmpty);
    });

    test('a failing track does not block the others', () async {
      // Exists on disk but cannot be read.
      final broken = cached('broken.mp3', mp3Bytes(seed: 1)).path;
      final good = cached('good.mp3', mp3Bytes(seed: 2));
      await createV1Database(box.dbPath, [broken, good.path]);
      Process.runSync('chmod', ['000', broken]);
      addTearDown(() => Process.runSync('chmod', ['600', broken]));

      await box.library.upgradePendingTracks();

      final tracks = await box.helper.getTracks();
      expect(tracks, hasLength(2));
      expect(tracks.map((t) => t.filePath), contains(broken));
      expect(await box.helper.pendingTracks(), hasLength(1));
    });

    Future<void> failUpdates() async => (await box.helper.database).execute('''
          CREATE TRIGGER fail_update BEFORE UPDATE ON tracks
          BEGIN SELECT RAISE(ABORT, 'simulated crash'); END
        ''');

    test('keeps the original when the database update fails', () async {
      final old = cached('old.mp3', mp3Bytes());
      await createV1Database(box.dbPath, [old.path]);
      await failUpdates();

      await box.library.upgradePendingTracks();

      expect(old.existsSync(), isTrue);
      expect((await box.helper.getTracks()).single.filePath, old.path);
    });

    test('resumes after dying between the copy and the update', () async {
      final old = cached('old.mp3', mp3Bytes());
      await createV1Database(box.dbPath, [old.path]);
      await failUpdates();
      await box.library.upgradePendingTracks();
      // A half-written copy must be replaced, never trusted.
      File(storedFiles().single).writeAsBytesSync([1, 2, 3]);
      await (await box.helper.database).execute('DROP TRIGGER fail_update');

      await box.library.upgradePendingTracks();

      final track = (await box.helper.getTracks()).single;
      expect(File(track.filePath).readAsBytesSync(), mp3Bytes());
      expect(old.existsSync(), isFalse);
    });
  });
}
