import 'dart:io';
import 'dart:typed_data';

import 'package:audio_metadata_reader/audio_metadata_reader.dart';

import '../models/tag_cleanup.dart';

class TrackTags {
  final String? title;
  final String? artist;
  final String? album;
  final int? year;
  final int? trackNumber;
  final int? discNumber;
  final int durationMs;
  final Uint8List? coverBytes;
  final String? coverMimeType;

  const TrackTags({
    this.title,
    this.artist,
    this.album,
    this.year,
    this.trackNumber,
    this.discNumber,
    this.durationMs = 0,
    this.coverBytes,
    this.coverMimeType,
  });
}

/// Never throws: a file with broken or unsupported tags must still be imported.
TrackTags readTrackTags(File file) {
  try {
    final metadata = readMetadata(file, getImage: true);
    final cover = _frontCover(metadata.pictures);
    final year = metadata.year?.year ?? 0;

    return TrackTags(
      title: cleanTag(metadata.title),
      artist: cleanArtist(_trackArtist(file) ?? metadata.artist),
      album: cleanTag(metadata.album),
      year: year > 0 ? year : null,
      trackNumber: metadata.trackNumber,
      discNumber: metadata.discNumber,
      durationMs: metadata.duration?.inMilliseconds ?? 0,
      coverBytes: cover?.bytes,
      coverMimeType: cover?.mimetype,
    );
  } catch (_) {
    return const TrackTags();
  }
}

/// For MP3 the package reports the album artist (TPE2) first, which shows
/// "Various Artists" on compilations, so the track artist is read separately.
String? _trackArtist(File file) {
  try {
    final tags = readAllMetadata(file, getImage: false);
    return tags is Mp3Metadata ? cleanTag(tags.leadPerformer) : null;
  } catch (_) {
    return null;
  }
}

Picture? _frontCover(List<Picture> pictures) {
  final usable = pictures.where((p) => p.bytes.isNotEmpty);
  return usable
          .where((p) => p.pictureType == PictureType.coverFront)
          .firstOrNull ??
      usable.firstOrNull;
}
