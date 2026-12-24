import 'package:path/path.dart' as p;
import 'package:sqflite/sqflite.dart';
import '../models/audio_track.dart';
import '../services/audio_picker_service.dart';

class DatabaseHelper {
  static final DatabaseHelper instance = DatabaseHelper._internal();
  DatabaseHelper._internal();

  static Database? _db;

  Future<Database> get database async {
    if (_db != null) return _db!;
    _db = await _initDb();
    return _db!;
  }

  Future<Database> _initDb() async {
    final dbPath = await getDatabasesPath();
    final path = p.join(dbPath, 'mymusicplayer.db');

    return openDatabase(
      path,
      version: 1,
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
      },
    );
  }

  Future<int> insertTracks(List<PickedAudioCandidate> candidates) async {
    if (candidates.isEmpty) return 0;

    final db = await database;
    final batch = db.batch();

    for (final item in candidates) {
      batch.insert(
        'tracks',
        {
          'title': item.title,
          'file_path': item.filePath,
          'duration_ms': 0,
          'created_at': item.createdAtMs,
        },
        conflictAlgorithm: ConflictAlgorithm.ignore,
      );
    }

    final results = await batch.commit(noResult: false);
    return results.where((r) => r != null && r != 0).length;
  }

  Future<List<AudioTrack>> getTracks() async {
    final db = await database;
    final rows = await db.query('tracks', orderBy: 'created_at DESC, id DESC');

    return rows
        .map(
          (row) => AudioTrack(
            id: row['id'] as int,
            title: row['title'] as String,
            filePath: row['file_path'] as String,
            durationMs: (row['duration_ms'] as int?) ?? 0,
          ),
        )
        .toList();
  }

  Future<void> deleteTrack(int id) async {
    final db = await database;
    await db.delete('tracks', where: 'id = ?', whereArgs: [id]);
  }
}