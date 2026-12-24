import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;
import 'package:path_provider/path_provider.dart';

import '../db/database_helper.dart';
import '../models/audio_track.dart';
import '../models/picked_audio.dart';
import '../models/tag_cleanup.dart';
import 'device_media.dart';
import 'library_directories.dart';
import 'library_maintenance.dart';
import 'track_storage.dart';
import 'track_tags.dart';

export 'library_directories.dart';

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
    DeviceMedia? media,
    Future<LibraryDirectories> Function()? directories,
  }) : _database = database ?? DatabaseHelper.instance,
       _media = media ?? DeviceMedia(),
       _directories = directories ?? _appDirectories;

  final DatabaseHelper _database;
  final DeviceMedia _media;
  final Future<LibraryDirectories> Function() _directories;
  late final _maintenance = LibraryMaintenance(_database, _media, _directories);

  static Future<LibraryDirectories> _appDirectories() async =>
      LibraryDirectories(
        documents: (await getApplicationDocumentsDirectory()).path,
        cache: (await getTemporaryDirectory()).path,
      );

  Future<List<AudioTrack>> getTracks() => _database.getTracks();

  /// Corrections live only in the database; files are never written.
  Future<void> applyTags(Map<int, Map<String, Object?>> changes) =>
      _database.updateTracks(changes);

  /// Run on start: drops the rows of deleted files and replaces the private
  /// copies of earlier versions with the originals.
  Future<void> syncWithDevice({ProgressCallback? onProgress}) async {
    if ((await _database.getTracks()).isEmpty) return;
    if (!await _media.hasPermission() &&
        await _media.requestPermission() != AudioAccess.granted) {
      return;
    }
    await _maintenance.removeMissingTracks();
    await _maintenance.migratePrivateCopies(onProgress: onProgress);
    await _maintenance.cleanUpLeftovers();
  }

  Future<void> migratePrivateCopies({ProgressCallback? onProgress}) =>
      _maintenance.migratePrivateCopies(onProgress: onProgress);

  /// Reads the tags from the files again, undoing corrections. Returns how
  /// many tracks were left as they are because their file cannot be read.
  Future<int> restoreOriginalTags(List<AudioTrack> tracks) async {
    final changes = <int, Map<String, Object?>>{};
    var skipped = 0;
    for (final track in tracks) {
      // Sin permiso el archivo existe pero sus etiquetas saldrian vacias.
      if (!await _isReadable(track.filePath)) {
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
    final here = await _database.findByPath(source);
    final twin = await _database.findByHash(hash);

    if (twin != null) {
      if (twin.filePath != source) await _reconcile(twin, source, here);
      return _Outcome.duplicate;
    }

    final stored = await indexTrack(
      path: source,
      hash: hash,
      coversDirectory: _covers(directories),
    );
    if (here != null) {
      // Cambio el contenido del archivo: las correcciones se conservan.
      await _database.updateTrack(here.id, {
        'content_hash': hash,
        'duration_ms': stored.tags.durationMs,
        'cover_path': stored.coverPath ?? here.coverPath,
      });
      return _Outcome.duplicate;
    }

    await _database.insertTrack({
      ..._columns(stored, source, hash, candidate.title),
      'created_at': candidate.createdAtMs,
    });
    return _Outcome.added;
  }

  /// [source] holds the content of [twin], whose row points somewhere else.
  /// [here] is a row for [source] whose old content no longer exists.
  Future<void> _reconcile(
    AudioTrack twin,
    String source,
    AudioTrack? here,
  ) async {
    final replace =
        await _maintenance.isPrivate(twin.filePath) ||
        !await _holds(twin.filePath, twin.contentHash!);

    if (replace) {
      await _database.repoint(twin.id, source, dropping: here?.id);
      await _maintenance.deletePrivateCopy(twin.filePath);
    } else if (here != null) {
      await _database.deleteTrack(here.id);
    }
  }

  Future<void> _upgrade(
    AudioTrack track,
    LibraryDirectories directories,
  ) async {
    final source = track.filePath;
    final hash = await hashFile(source);
    final twin = await _database.findByHash(hash);

    if (twin != null && await _holds(twin.filePath, hash)) {
      await _database.deleteTrack(track.id);
    } else {
      // Siempre una copia propia: la ruta del gemelo puede ser del usuario.
      final destination = _destination(directories, source, hash);
      final stored = await storeTrack(
        source: source,
        destination: destination,
        hash: hash,
        coversDirectory: _covers(directories),
      );
      if (twin == null) {
        await _database.updateTrack(
          track.id,
          _columns(stored, destination, hash, track.title),
        );
      } else {
        await _database.repoint(twin.id, destination, dropping: track.id);
      }
    }

    await _discard(source, directories);
  }

  Future<bool> _isReadable(String path) async {
    try {
      final file = await File(path).open();
      try {
        await file.read(1);
      } finally {
        await file.close();
      }
      return true;
    } on FileSystemException {
      return false;
    }
  }

  Future<bool> _holds(String path, String hash) async =>
      await _isReadable(path) && await hashFile(path) == hash;

  String _covers(LibraryDirectories directories) =>
      p.join(directories.documents, 'covers');

  String _destination(
    LibraryDirectories directories,
    String source,
    String hash,
  ) => p.join(
    directories.documents,
    'tracks',
    '$hash${p.extension(source).toLowerCase()}',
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

  /// Removes the throwaway copy of version 1. Anything outside the cache may
  /// be the user's own file.
  Future<void> _discard(String source, LibraryDirectories directories) async {
    try {
      final cache = await Directory(directories.cache).resolveSymbolicLinks();
      final real = await File(source).resolveSymbolicLinks();
      if (!p.isWithin(cache, real)) return;
      await _maintenance.deletePrivateCopy(source);
    } on FileSystemException catch (error) {
      debugPrint('Could not delete $source: $error');
    }
  }
}
