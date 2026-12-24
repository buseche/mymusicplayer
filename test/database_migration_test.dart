import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mymusicplayer/db/database_helper.dart';
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

import 'support/v1_database.dart';

void main() {
  late Directory dir;

  setUpAll(sqfliteFfiInit);
  setUp(() => dir = Directory.systemTemp.createTempSync('db'));
  tearDown(() => dir.deleteSync(recursive: true));

  test('upgrades a v1 database keeping every row', () async {
    final path = '${dir.path}/music.db';
    await createV1Database(path, ['/cache/one.mp3', '/cache/two.mp3']);
    final helper = DatabaseHelper(path: path, factory: databaseFactoryFfi);
    addTearDown(helper.close);

    final tracks = await helper.getTracks();

    expect(tracks.map((t) => t.filePath), ['/cache/two.mp3', '/cache/one.mp3']);
    expect(tracks.first.title, 'two');
    expect(tracks.first.artist, isNull);
    expect(tracks.first.coverPath, isNull);
    expect(await helper.pendingTracks(), hasLength(2));
  });

  test('creates the tag columns on a fresh install', () async {
    final helper = DatabaseHelper(
      path: '${dir.path}/music.db',
      factory: databaseFactoryFfi,
    );
    addTearDown(helper.close);

    final columns = await (await helper.database).rawQuery(
      'PRAGMA table_info(tracks)',
    );

    expect(
      columns.map((c) => c['name']),
      containsAll([
        'artist',
        'album',
        'year',
        'track_number',
        'cover_path',
        'content_hash',
        'disc_number',
        'source_title',
      ]),
    );
  });
}
