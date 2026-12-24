import '../models/audio_track.dart';
import '../models/release.dart';
import '../models/tag_cleanup.dart';
import '../models/tag_matcher.dart';
import 'library_service.dart';
import 'musicbrainz_client.dart';

/// Corrects the stored tags of an album and keeps the app showing them.
class TagEditor {
  TagEditor({
    required this.library,
    required this.musicBrainz,
    required this.onChanged,
  });

  final LibraryService library;
  final MusicBrainzClient musicBrainz;

  /// Reloads the screens and the queue after the database changes.
  final Future<void> Function() onChanged;

  /// Candidate editions, the most likely first.
  Future<List<ReleaseSummary>> search({
    String? artist,
    required String album,
    required int trackCount,
  }) async => rankReleases(
    await musicBrainz.searchReleases(
      artist: cleanArtist(artist),
      album: searchAlbum(album),
    ),
    trackCount,
  );

  Future<Release> load(String releaseId) => musicBrainz.fetchRelease(releaseId);

  /// Only [confirmed] proposals are written.
  Future<void> apply(List<TrackProposal> confirmed) async {
    await library.applyTags({
      for (final proposal in confirmed)
        if (proposal.proposed case final tags?)
          proposal.track.id: tags.toColumns(),
    });
    await onChanged();
  }

  /// Returns how many tracks could not be restored.
  Future<int> restore(List<AudioTrack> tracks) async {
    final skipped = await library.restoreOriginalTags(tracks);
    await onChanged();
    return skipped;
  }
}
