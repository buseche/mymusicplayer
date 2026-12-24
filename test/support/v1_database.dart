import 'package:path/path.dart' as p;
import 'package:sqflite_common_ffi/sqflite_ffi.dart';

/// The exact schema shipped in version 1 of the app.
Future<void> createV1Database(String path, List<String> filePaths) async {
  final db = await databaseFactoryFfi.openDatabase(
    path,
    options: OpenDatabaseOptions(
      version: 1,
      onCreate: (db, _) => db.execute('''
        CREATE TABLE tracks (
          id INTEGER PRIMARY KEY AUTOINCREMENT,
          title TEXT NOT NULL,
          file_path TEXT NOT NULL UNIQUE,
          duration_ms INTEGER DEFAULT 0,
          created_at INTEGER NOT NULL
        )
      '''),
    ),
  );
  for (var i = 0; i < filePaths.length; i++) {
    await db.insert('tracks', {
      'title': p.basenameWithoutExtension(filePaths[i]),
      'file_path': filePaths[i],
      'created_at': 1000 + i,
    });
  }
  await db.close();
}
