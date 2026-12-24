import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mymusicplayer/services/device_media.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/audio_fixtures.dart';
import 'support/library_sandbox.dart';

void main() {
  late LibrarySandbox box;

  setUpAll(sqfliteFfiInit);
  setUp(() => box = LibrarySandbox());
  tearDown(() => box.dispose());

  Future<List<String>> paths() async => [
    for (final track in await box.helper.getTracks()) track.filePath,
  ];

  Future<void> row(String path, {String? hash}) => box.helper.insertTrack({
    'title': path,
    'file_path': path,
    'content_hash': hash ?? path,
    'created_at': 1,
  });

  group('removing missing tracks', () {
    late File present;
    late String gone;

    setUp(() async {
      present = box.onDevice('Music/here.mp3', mp3Bytes());
      gone = '${box.device.path}/Music/gone.mp3';
      await row(present.path);
      await row(gone);
    });

    test('removes only the rows whose file is gone', () async {
      await box.library.syncWithDevice();

      expect(await paths(), [present.path]);
    });

    test('removes nothing without permission', () async {
      box.media
        ..granted = false
        ..answer = AudioAccess.denied;

      await box.library.syncWithDevice();

      expect(await paths(), hasLength(2));
      expect(box.media.requests, 1);
    });

    test('asks for permission and then removes', () async {
      box.media.granted = false;

      await box.library.syncWithDevice();

      expect(await paths(), [present.path]);
    });

    test('does not ask for permission with an empty library', () async {
      await (await box.helper.database).delete('tracks');
      box.media.granted = false;

      await box.library.syncWithDevice();

      expect(box.media.requests, 0);
    });

    test('keeps tracks of a volume that is not mounted', () async {
      final card = '${box.root.path}/card';
      await row('$card/song.mp3');

      await box.library.syncWithDevice();

      expect(await paths(), unorderedEquals([present.path, '$card/song.mp3']));
    });

    test('keeps everything when the volume looks empty', () async {
      box.device.deleteSync(recursive: true);
      box.device.createSync();

      await box.library.syncWithDevice();

      expect(await paths(), hasLength(2));
    });

    test('keeps a track whose existence cannot be determined', () async {
      final locked = box.onDevice('Locked/song.mp3', mp3Bytes(seed: 3));
      await row(locked.path);
      Process.runSync('chmod', ['000', locked.parent.path]);
      addTearDown(() => Process.runSync('chmod', ['700', locked.parent.path]));

      await box.library.syncWithDevice();

      expect(await paths(), unorderedEquals([present.path, locked.path]));
    });

    test('removes nothing if permission is lost during the scan', () async {
      box.media.grantedAnswers.addAll([true, true, false]);

      await box.library.syncWithDevice();

      expect(await paths(), hasLength(2));
    });

    test('removes nothing if the volume leaves during the scan', () async {
      box.media.volumeAnswers.addAll([
        [box.device.path],
        [],
      ]);

      await box.library.syncWithDevice();

      expect(await paths(), hasLength(2));
    });
  });

  group('migrating private copies', () {
    test('points at the original and deletes the copy', () async {
      final copy = await box.privateCopy(mp3Bytes(), title: 'Fixed');
      final original = box.onDevice('Music/song.mp3', mp3Bytes());
      box.media.index(original, isMusic: false);
      final before = (await box.helper.getTracks()).single;
      final progress = <(int, int)>[];

      await box.library.syncWithDevice(
        onProgress: (done, total) => progress.add((done, total)),
      );

      final after = (await box.helper.getTracks()).single;
      expect(after.filePath, original.path);
      expect(
        (after.id, after.title, after.contentHash),
        (before.id, 'Fixed', before.contentHash),
      );
      expect(progress, [(0, 1), (1, 1)]);
      expect(copy.existsSync(), isFalse);
      expect(original.existsSync(), isTrue);
    });

    test('keeps the copy without an identical original', () async {
      final copy = await box.privateCopy(mp3Bytes(seed: 1));
      box.media.index(box.onDevice('same size.mp3', mp3Bytes(seed: 2)));

      await box.library.syncWithDevice();

      expect(await paths(), [copy.path]);
      expect(copy.existsSync(), isTrue);
    });

    test('does nothing without permission', () async {
      final copy = await box.privateCopy(mp3Bytes());
      box.media.index(box.onDevice('song.mp3', mp3Bytes()));
      box.media.granted = false;

      await box.library.migratePrivateCopies();

      expect(await paths(), [copy.path]);
      expect(copy.existsSync(), isTrue);
    });

    test('keeps the copy when the database update fails', () async {
      final copy = await box.privateCopy(mp3Bytes());
      box.media.index(box.onDevice('song.mp3', mp3Bytes()));
      await (await box.helper.database).execute('''
        CREATE TRIGGER fail_update BEFORE UPDATE ON tracks
        BEGIN SELECT RAISE(ABORT, 'simulated crash'); END
      ''');

      await box.library.syncWithDevice();

      expect(await paths(), [copy.path]);
      expect(copy.existsSync(), isTrue);
    });

    test('skips an original another row already uses', () async {
      final copy = await box.privateCopy(mp3Bytes());
      final original = box.onDevice('song.mp3', mp3Bytes());
      await row(original.path, hash: 'stale');
      box.media.index(original);

      await box.library.syncWithDevice();

      expect(await paths(), unorderedEquals([copy.path, original.path]));
      expect(copy.existsSync(), isTrue);
    });

    test('an unreadable candidate does not block the others', () async {
      final first = await box.privateCopy(mp3Bytes(seed: 1));
      final second = await box.privateCopy(mp3Bytes(seed: 2));
      final broken = box.onDevice('broken.mp3', mp3Bytes(seed: 1));
      box.media.index(broken);
      final good = box.onDevice('good.mp3', mp3Bytes(seed: 2));
      box.media.index(good);
      Process.runSync('chmod', ['000', broken.path]);
      addTearDown(() => Process.runSync('chmod', ['600', broken.path]));

      await box.library.syncWithDevice();

      expect(await paths(), unorderedEquals([first.path, good.path]));
      expect(second.existsSync(), isFalse);
    });
  });

  group('leftovers', () {
    test('removes a copy left after the database was updated', () async {
      final original = box.onDevice('song.mp3', mp3Bytes());
      final copy = await box.privateCopy(mp3Bytes());
      final id = (await box.helper.getTracks()).single.id;
      await box.helper.updateTrack(id, {'file_path': original.path});
      final partial = box.write(box.documents, 'tracks/x.mp3.tmp', [1]);

      await box.library.syncWithDevice();

      expect(copy.existsSync(), isFalse);
      expect(partial.existsSync(), isFalse);
      expect(original.existsSync(), isTrue);
    });

    test('keeps copies that are not certainly redundant', () async {
      await row(box.onDevice('other.mp3', mp3Bytes(seed: 9)).path);
      final orphan = box.write(box.documents, 'tracks/abc.mp3', mp3Bytes());
      final kept = await box.privateCopy(mp3Bytes(seed: 2));

      await box.library.syncWithDevice();

      expect(orphan.existsSync(), isTrue);
      expect(kept.existsSync(), isTrue);
    });

    test('cleans only unreferenced picker copies from the cache', () async {
      final used = box.write(box.cache, 'file_picker/1/used.mp3', mp3Bytes());
      final unused = box.write(box.cache, 'file_picker/2/unused.mp3', [1]);
      final other = box.write(box.cache, 'other/file.bin', [1]);
      final alias = Link('${box.root.path}/alias')..createSync(box.cache.path);
      await row('${alias.path}/file_picker/1/used.mp3');

      await box.library.syncWithDevice();

      expect(used.existsSync(), isTrue);
      expect(unused.existsSync(), isFalse);
      expect(other.existsSync(), isTrue);
    });
  });
}
