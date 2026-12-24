import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../models/audio_track.dart';
import '../models/tag_cleanup.dart';

class DatabaseHelper {
  DatabaseHelper({this.path, this.factory});

  static final DatabaseHelper instance = DatabaseHelper();

  final String? path;
  final DatabaseFactory? factory;
  Future<Database>? _db;

  Future<Database> get database => _db ??= _open().onError((error, stack) {
    _db = null;
    Error.throwWithStackTrace(error!, stack);
  });

  Future<Database> _open() async {
    final opener = factory ?? databaseFactory;
    final file =
        path ?? p.join(await opener.getDatabasesPath(), 'mymusicplayer.db');

    return opener.openDatabase(
      file,
      options: OpenDatabaseOptions(
        version: 3,
        onCreate: (db, version) async {
          await db.execute('''
            CREATE TABLE tracks (
              id INTEGER PRIMARY KEY AUTOINCREMENT,
              title TEXT NOT NULL,
              file_path TEXT NOT NULL UNIQUE,
              duration_ms INTEGER DEFAULT 0,
              created_at INTEGER NOT NULL
            )
          ''');
          await _addTagColumns(db);
          await _addCorrectionColumns(db);
        },
        onUpgrade: (db, oldVersion, newVersion) async {
          if (oldVersion < 2) await _addTagColumns(db);
          await _addCorrectionColumns(db);
        },
      ),
    );
  }

  // Only the schema changes here. File work happens later, outside this
  // transaction, because a rollback cannot undo moved files.
  Future<void> _addTagColumns(Database db) async {
    for (final column in const [
      'artist TEXT',
      'album TEXT',
      'year INTEGER',
      'track_number INTEGER',
      'cover_path TEXT',
      'content_hash TEXT',
    ]) {
      await db.execute('ALTER TABLE tracks ADD COLUMN $column');
    }
    await db.execute(
      'CREATE UNIQUE INDEX tracks_content_hash ON tracks (content_hash)',
    );
  }

  Future<void> _addCorrectionColumns(Database db) async {
    await db.execute('ALTER TABLE tracks ADD COLUMN disc_number INTEGER');
    await db.execute('ALTER TABLE tracks ADD COLUMN source_title TEXT');

    for (final row in await db.query('tracks')) {
      final title = row['title'] as String;
      final clean = cleanTag(title) ?? title;
      await db.update(
        'tracks',
        {
          'title': clean,
          'source_title': clean,
          'artist': cleanArtist(row['artist'] as String?),
          'album': cleanTag(row['album'] as String?),
        },
        where: 'id = ?',
        whereArgs: [row['id']],
      );
    }
  }

  Future<List<AudioTrack>> getTracks() => _query();

  /// Title the track had when imported, before any correction.
  Future<String?> sourceTitle(int id) async {
    final rows = await (await database).query(
      'tracks',
      columns: ['source_title'],
      where: 'id = ?',
      whereArgs: [id],
    );
    return rows.firstOrNull?['source_title'] as String?;
  }

  /// All or nothing, so an album is never left half corrected.
  Future<void> updateTracks(Map<int, Map<String, Object?>> changes) async {
    await (await database).transaction((db) async {
      for (final MapEntry(key: id, value: values) in changes.entries) {
        await db.update('tracks', values, where: 'id = ?', whereArgs: [id]);
      }
    });
  }

  /// Tracks imported by version 1 that still need their tags and a copy.
  Future<List<AudioTrack>> pendingTracks() =>
      _query(where: 'content_hash IS NULL', orderBy: 'id');

  Future<AudioTrack?> findByHash(String hash) async =>
      (await _query(where: 'content_hash = ?', args: [hash])).firstOrNull;

  Future<AudioTrack?> findByPath(String filePath) async =>
      (await _query(where: 'file_path = ?', args: [filePath])).firstOrNull;

  /// Moves a row to [filePath], removing the row [dropping] that it replaces.
  Future<void> repoint(int id, String filePath, {int? dropping}) async {
    await (await database).transaction((db) async {
      if (dropping != null) {
        await db.delete('tracks', where: 'id = ?', whereArgs: [dropping]);
      }
      await db.update(
        'tracks',
        {'file_path': filePath},
        where: 'id = ?',
        whereArgs: [id],
      );
    });
  }

  Future<void> deleteTracks(List<int> ids) async {
    await (await database).transaction((db) async {
      for (final id in ids) {
        await db.delete('tracks', where: 'id = ?', whereArgs: [id]);
      }
    });
  }

  Future<bool> isPathReferenced(String filePath) async =>
      (await _query(where: 'file_path = ?', args: [filePath])).isNotEmpty;

  Future<void> insertTrack(Map<String, Object?> values) async {
    await (await database).insert('tracks', values);
  }

  Future<void> updateTrack(int id, Map<String, Object?> values) async {
    await (await database).update(
      'tracks',
      values,
      where: 'id = ?',
      whereArgs: [id],
    );
  }

  Future<void> deleteTrack(int id) async {
    await (await database).delete('tracks', where: 'id = ?', whereArgs: [id]);
  }

  Future<void> close() async {
    final db = _db;
    _db = null;
    if (db != null) await (await db).close();
  }

  Future<List<AudioTrack>> _query({
    String? where,
    List<Object?>? args,
    String orderBy = 'created_at DESC, id DESC',
  }) async {
    final rows = await (await database).query(
      'tracks',
      where: where,
      whereArgs: args,
      orderBy: orderBy,
    );

    return [
      for (final row in rows)
        AudioTrack(
          id: row['id'] as int,
          title: row['title'] as String,
          filePath: row['file_path'] as String,
          durationMs: (row['duration_ms'] as int?) ?? 0,
          artist: row['artist'] as String?,
          album: row['album'] as String?,
          year: row['year'] as int?,
          trackNumber: row['track_number'] as int?,
          discNumber: row['disc_number'] as int?,
          coverPath: row['cover_path'] as String?,
          contentHash: row['content_hash'] as String?,
        ),
    ];
  }
}
