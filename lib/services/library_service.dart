import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../db/database_helper.dart';
import '../models/audio_track.dart';
import '../models/tag_cleanup.dart';
import 'audio_picker_service.dart';
import 'track_storage.dart';
import 'track_tags.dart';

typedef ProgressCallback = void Function(int done, int total);

class LibraryDirectories {
  final String documents;

  /// Only files under this directory may ever be deleted.
  final String cache;

  const LibraryDirectories({required this.documents, required this.cache});
}

class ImportResult {
  final int added;
  final int duplicates;
  final int failed;

  const ImportResult({this.added = 0, this.duplicates = 0, this.failed = 0});
}

enum _Outcome { added, duplicate, failed }

class LibraryService {
  LibraryService({
    DatabaseHelper? database,
    Future<LibraryDirectories> Function()? directories,
  }) : _database = database ?? DatabaseHelper.instance,
       _directories = directories ?? _appDirectories;

  final DatabaseHelper _database;
  final Future<LibraryDirectories> Function() _directories;

  static Future<LibraryDirectories> _appDirectories() async =>
      LibraryDirectories(
        documents: (await getApplicationDocumentsDirectory()).path,
        cache: (await getTemporaryDirectory()).path,
      );

  Future<List<AudioTrack>> getTracks() => _database.getTracks();

  /// Corrections live only in the database; files are never written.
  Future<void> applyTags(Map<int, Map<String, Object?>> changes) =>
      _database.updateTracks(changes);

  /// Reads the tags from the files again, undoing corrections. Returns how
  /// many tracks were left as they are because their file is gone.
  Future<int> restoreOriginalTags(List<AudioTrack> tracks) async {
    final changes = <int, Map<String, Object?>>{};
    var skipped = 0;
    for (final track in tracks) {
      if (!await File(track.filePath).exists()) {
        skipped++;
        continue;
      }
      final tags = await readTagsInBackground(track.filePath);
      changes[track.id] = _tagColumns(
        tags,
        await _database.sourceTitle(track.id) ?? track.title,
      );
    }
    await _database.updateTracks(changes);
    return skipped;
  }

  Future<ImportResult> importFiles(
    List<PickedAudioCandidate> candidates, {
    ProgressCallback? onProgress,
  }) async {
    if (candidates.isEmpty) return const ImportResult();

    final directories = await _directories();
    final outcomes = <_Outcome>[];
    onProgress?.call(0, candidates.length);

    for (final candidate in candidates) {
      try {
        outcomes.add(await _import(candidate, directories));
      } catch (error) {
        debugPrint('Import failed for ${candidate.filePath}: $error');
        outcomes.add(_Outcome.failed);
      }
      onProgress?.call(outcomes.length, candidates.length);
    }

    int count(_Outcome outcome) => outcomes.where((o) => o == outcome).length;
    return ImportResult(
      added: count(_Outcome.added),
      duplicates: count(_Outcome.duplicate),
      failed: count(_Outcome.failed),
    );
  }

  /// Back-fills tracks imported by version 1. It is resumable: a track stays
  /// pending until its row points at the permanent copy, and the original is
  /// deleted only after that.
  Future<void> upgradePendingTracks({ProgressCallback? onProgress}) async {
    final pending = [
      for (final track in await _database.pendingTracks())
        if (await File(track.filePath).exists()) track,
    ];
    if (pending.isEmpty) return;

    final directories = await _directories();
    onProgress?.call(0, pending.length);

    for (var i = 0; i < pending.length; i++) {
      try {
        await _upgrade(pending[i], directories);
      } catch (error) {
        debugPrint('Upgrade failed for ${pending[i].filePath}: $error');
      }
      onProgress?.call(i + 1, pending.length);
    }
  }

  Future<_Outcome> _import(
    PickedAudioCandidate candidate,
    LibraryDirectories directories,
  ) async {
    final source = candidate.filePath;
    final hash = await hashFile(source);
    final existing = await _database.findByHash(hash);
    var outcome = _Outcome.duplicate;

    if (existing == null) {
      final destination = _destination(directories, source, hash);
      final stored = await _store(source, destination, hash, directories);
      await _database.insertTrack({
        ..._columns(stored, destination, hash, candidate.title),
        'created_at': candidate.createdAtMs,
      });
      outcome = _Outcome.added;
    } else if (!await File(existing.filePath).exists()) {
      await _store(source, existing.filePath, hash, directories);
    }

    await _discard(source, directories);
    return outcome;
  }

  Future<void> _upgrade(
    AudioTrack track,
    LibraryDirectories directories,
  ) async {
    final source = track.filePath;
    final hash = await hashFile(source);
    final twin = await _database.findByHash(hash);
    final destination =
        twin?.filePath ?? _destination(directories, source, hash);
    final stored = await _store(source, destination, hash, directories);

    if (twin == null) {
      await _database.updateTrack(
        track.id,
        _columns(stored, destination, hash, track.title),
      );
    } else {
      await _database.deleteTrack(track.id);
    }

    await _discard(source, directories);
  }

  String _destination(
    LibraryDirectories directories,
    String source,
    String hash,
  ) => p.join(
    directories.documents,
    'tracks',
    '$hash${p.extension(source).toLowerCase()}',
  );

  Future<StoredTrack> _store(
    String source,
    String destination,
    String hash,
    LibraryDirectories directories,
  ) => storeTrack(
    source: source,
    destination: destination,
    hash: hash,
    coversDirectory: p.join(directories.documents, 'covers'),
  );

  Map<String, Object?> _columns(
    StoredTrack stored,
    String path,
    String hash,
    String fallbackTitle,
  ) {
    final title = cleanTag(fallbackTitle) ?? fallbackTitle;

    return {
      ..._tagColumns(stored.tags, title),
      // Restaurar un archivo sin titulo necesita el nombre con que llego.
      'source_title': title,
      'file_path': path,
      'duration_ms': stored.tags.durationMs,
      'cover_path': stored.coverPath,
      'content_hash': hash,
    };
  }

  Map<String, Object?> _tagColumns(TrackTags tags, String fallbackTitle) => {
    'title': tags.title ?? fallbackTitle,
    'artist': tags.artist,
    'album': tags.album,
    'year': tags.year,
    'track_number': tags.trackNumber,
    'disc_number': tags.discNumber,
  };

  /// Removes the picker's throwaway copy. Anything outside the cache may be
  /// the user's own file, and a path still referenced by a row is in use.
  Future<void> _discard(String source, LibraryDirectories directories) async {
    try {
      // Android may report the same cache through a symlink (/data/user/0).
      final cache = await Directory(directories.cache).resolveSymbolicLinks();
      final real = await File(source).resolveSymbolicLinks();
      if (!p.isWithin(cache, real)) return;
      if (await _database.isPathReferenced(source)) return;
      await File(source).delete();
    } on FileSystemException catch (error) {
      debugPrint('Could not delete $source: $error');
    }
  }
}
