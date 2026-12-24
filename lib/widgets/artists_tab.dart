import 'package:flutter/material.dart';

import '../models/artist_catalog.dart';
import '../models/audio_track.dart';
import '../screens/artist_screen.dart';
import '../services/audio_player_service.dart';
import '../services/tag_editor.dart';
import 'artist_tile.dart';
import 'section_header.dart';

/// Alphabetical index of artists.
class ArtistsTab extends StatelessWidget {
  final AudioPlayerService audioService;
  final ValueNotifier<List<AudioTrack>> tracks;
  final ValueNotifier<bool> upgrading;
  final TagEditor tagEditor;

  const ArtistsTab({
    super.key,
    required this.audioService,
    required this.tracks,
    required this.upgrading,
    required this.tagEditor,
  });

  @override
  Widget build(BuildContext context) {
    return ValueListenableBuilder<List<AudioTrack>>(
      valueListenable: tracks,
      builder: (context, library, _) {
        if (library.isEmpty) {
          return const Center(child: Text('No hay audios indexados aún.'));
        }

        final rows = _rows(context, buildArtistCatalog(library));
        return ListView.builder(
          key: const PageStorageKey('artists'),
          itemCount: rows.length,
          itemBuilder: (context, index) => rows[index],
        );
      },
    );
  }

  List<Widget> _rows(BuildContext context, List<ArtistEntry> artists) {
    final rows = <Widget>[];
    String? section;
    for (final artist in artists) {
      if (artist.section == null) {
        rows.add(const Divider());
      } else if (artist.section != section) {
        section = artist.section;
        rows.add(SectionHeader(section!));
      }
      rows.add(ArtistTile(artist: artist, onTap: () => _open(context, artist)));
    }
    return rows;
  }

  void _open(BuildContext context, ArtistEntry artist) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ArtistScreen(
          artistKey: artist.key,
          audioService: audioService,
          tracks: tracks,
          upgrading: upgrading,
          tagEditor: tagEditor,
        ),
      ),
    );
  }
}
