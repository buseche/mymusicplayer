import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:path/path.dart' as p;

import '../db/database_helper.dart';
import '../models/audio_track.dart';
import 'device_media.dart';
import 'library_directories.dart';
import 'track_storage.dart';

/// Keeps the rows and the files they point at consistent. Every deletion in
/// here errs towards keeping: a doubt means nothing is removed.
class LibraryMaintenance {
  LibraryMaintenance(this._database, this._media, this._directories);

  final DatabaseHelper _database;
  final DeviceMedia _media;
  final Future<LibraryDirectories> Function() _directories;

  /// Removes the rows of files that are certainly gone.
  Future<void> removeMissingTracks() async {
    if (!await _media.hasPermission()) return;
    final suspects = await _missing(await _database.getTracks());
    if (suspects.isEmpty) return;

    // El recorrido tarda: el permiso o la tarjeta pueden haberse ido.
    if (!await _media.hasPermission()) return;
    final gone = await _missing(suspects);
    await _database.deleteTracks([for (final track in gone) track.id]);
  }

  /// Points rows still using a private copy at the identical original on the
  /// device, then deletes the copy. A copy without an original stays.
  Future<void> migratePrivateCopies({ProgressCallback? onProgress}) async {
    if (!await _media.hasPermission()) return;
    final copies = [
      for (final track in await _database.getTracks())
        if (track.contentHash != null &&
            await isPrivate(track.filePath) &&
            await File(track.filePath).exists())
          track,
    ];
    if (copies.isEmpty) return;

    final bySize = <int, List<String>>{};
    for (final file in await _media.audioFiles()) {
      if (await isPrivate(file.path)) continue;
      bySize.putIfAbsent(file.size, () => []).add(file.path);
    }

    final hashes = <String, String>{};
    onProgress?.call(0, copies.length);
    for (var i = 0; i < copies.length; i++) {
      try {
        await _migrate(copies[i], bySize, hashes);
      } catch (error) {
        debugPrint('Migration failed for ${copies[i].filePath}: $error');
      }
      onProgress?.call(i + 1, copies.length);
    }
  }

  /// Removes what interrupted runs and the old file picker left behind.
  Future<void> cleanUpLeftovers() async {
    final directories = await _directories();
    final tracks = await _database.getTracks();
    final referenced = {
      for (final track in tracks) await _realPath(track.filePath),
    };

    for (final file in await _files(_copies(directories))) {
      if (referenced.contains(await _realPath(file.path))) continue;
      if (file.path.endsWith('.tmp') || await _isRedundant(file, tracks)) {
        await _delete(file);
      }
    }

    final picked = p.join(directories.cache, 'file_picker');
    for (final file in await _files(picked, recursive: true)) {
      if (referenced.contains(await _realPath(file.path))) continue;
      await _delete(file);
    }
  }

  /// Deletes an app copy, never anything outside the app's own directories
  /// nor a file a row still uses.
  Future<void> deletePrivateCopy(String path) async {
    if (!await isPrivate(path)) return;
    if (await _database.isPathReferenced(path)) return;
    await _delete(File(path));
  }

  /// Whether [path] lives in the app's own directories.
  Future<bool> isPrivate(String path) async {
    final directories = await _directories();
    // Android puede exponer la misma carpeta por un enlace (/data/user/0).
    final real = await _realPath(path);
    for (final root in [directories.documents, directories.cache]) {
      if (p.isWithin(await _realPath(root), real)) return true;
    }
    return false;
  }

  String _copies(LibraryDirectories directories) =>
      p.join(directories.documents, 'tracks');

  Future<void> _migrate(
    AudioTrack track,
    Map<int, List<String>> bySize,
    Map<String, String> hashes,
  ) async {
    final size = await File(track.filePath).length();
    for (final candidate in bySize[size] ?? const <String>[]) {
      if (await _database.isPathReferenced(candidate)) continue;
      try {
        hashes[candidate] ??= await hashFile(candidate);
      } on Exception catch (error) {
        debugPrint('Could not read $candidate: $error');
        continue;
      }
      if (hashes[candidate] != track.contentHash) continue;

      await _database.updateTrack(track.id, {'file_path': candidate});
      await deletePrivateCopy(track.filePath);
      return;
    }
  }

  Future<List<AudioTrack>> _missing(List<AudioTrack> tracks) async {
    final directories = await _directories();
    final volumes = await _media.mountedVolumes();
    final own = [directories.documents, directories.cache];

    return [
      for (final track in tracks)
        if (await _isMissing(track.filePath, own, volumes)) track,
    ];
  }

  Future<bool> _isMissing(
    String path,
    List<String> own,
    List<String> volumes,
  ) async {
    if (!own.any((root) => p.isWithin(root, path))) {
      final volume = volumes.where((v) => p.isWithin(v, path)).firstOrNull;
      if (volume == null || !await _hasEntries(volume)) return false;
    }
    try {
      await File(path).length();
      return false;
    } on PathNotFoundException {
      return true;
    } on FileSystemException {
      return false;
    }
  }

  /// An unmounted volume shows up as an empty or unreadable directory.
  Future<bool> _hasEntries(String directory) async {
    try {
      return !await Directory(directory).list().isEmpty;
    } on FileSystemException {
      return false;
    }
  }

  /// A copy whose row already uses another file with that very content.
  Future<bool> _isRedundant(File copy, List<AudioTrack> tracks) async {
    final hash = p.basenameWithoutExtension(copy.path);
    final owner = tracks.where((t) => t.contentHash == hash).firstOrNull;
    if (owner == null) return false;
    try {
      return await hashFile(owner.filePath) == hash;
    } on Exception {
      return false;
    }
  }

  Future<List<File>> _files(String directory, {bool recursive = false}) async {
    final target = Directory(directory);
    if (!await target.exists()) return const [];
    return [
      await for (final entry in target.list(
        recursive: recursive,
        followLinks: false,
      ))
        if (entry is File) entry,
    ];
  }

  Future<String> _realPath(String path) async {
    try {
      return await File(path).resolveSymbolicLinks();
    } on FileSystemException {
      // Puede no existir; para un directorio resolveSymbolicLinks ya sirve.
      return path;
    }
  }

  Future<void> _delete(File file) async {
    try {
      await file.delete();
    } on FileSystemException catch (error) {
      debugPrint('Could not delete ${file.path}: $error');
    }
  }
}
