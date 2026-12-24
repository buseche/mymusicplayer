import 'package:flutter/material.dart';

import '../models/audio_track.dart';
import '../models/library_search.dart';
import '../services/audio_player_service.dart';
import '../services/tag_editor.dart';
import '../widgets/artist_tile.dart';
import '../widgets/cover_image.dart';
import '../widgets/player_bar.dart';
import '../widgets/section_header.dart';
import '../widgets/track_tile.dart';
import 'artist_screen.dart';

/// Offline search of songs, artists and albums.
class SearchScreen extends StatefulWidget {
  final AudioPlayerService audioService;
  final ValueNotifier<List<AudioTrack>> tracks;
  final ValueNotifier<bool> upgrading;
  final TagEditor tagEditor;

  const SearchScreen({
    super.key,
    required this.audioService,
    required this.tracks,
    required this.upgrading,
    required this.tagEditor,
  });

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  final _query = TextEditingController();
  final _focus = FocusNode();
  SearchIndex? _index;

  @override
  void dispose() {
    _query.dispose();
    _focus.dispose();
    super.dispose();
  }

  SearchIndex _indexOf(List<AudioTrack> library) {
    final index = _index;
    if (index != null && identical(index.library, library)) return index;
    return _index = SearchIndex(library);
  }

  void _clear() {
    _query.clear();
    _focus.requestFocus();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: TextField(
          controller: _query,
          focusNode: _focus,
          autofocus: true,
          textInputAction: TextInputAction.search,
          decoration: const InputDecoration(
            hintText: 'Buscar',
            border: InputBorder.none,
          ),
        ),
        actions: [
          ValueListenableBuilder(
            valueListenable: _query,
            builder: (context, value, _) => value.text.isEmpty
                ? const SizedBox.shrink()
                : IconButton(
                    icon: const Icon(Icons.clear),
                    tooltip: 'Borrar búsqueda',
                    onPressed: _clear,
                  ),
          ),
        ],
      ),
      // La barra va en el cuerpo: como bottomNavigationBar el teclado la tapa.
      body: Column(
        children: [
          Expanded(
            child: MediaQuery.removePadding(
              context: context,
              removeBottom: true,
              child: ListenableBuilder(
                listenable: Listenable.merge([
                  _query,
                  widget.tracks,
                  widget.upgrading,
                  widget.audioService.track,
                ]),
                builder: (context, _) => _results(),
              ),
            ),
          ),
          PlayerBar(audioService: widget.audioService),
        ],
      ),
    );
  }

  Widget _results() {
    final library = widget.tracks.value;
    final query = _query.text.trim();
    if (library.isEmpty) return _message('No hay audios indexados aún.');
    if (query.isEmpty) return _message('Busca canciones, artistas o álbumes.');

    final results = _indexOf(library).search(query);
    if (results.isEmpty) return _message('No hay resultados para "$query".');

    final rows = _rows(results);
    return ListView.builder(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      itemCount: rows.length,
      itemBuilder: (context, index) => rows[index],
    );
  }

  Widget _message(String text) => Center(
    child: SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Text(text, textAlign: TextAlign.center),
    ),
  );

  List<Widget> _rows(SearchResults results) {
    final currentId = widget.audioService.track.value?.id;
    return [
      if (results.songs.isNotEmpty) const SectionHeader('Canciones'),
      for (final match in results.songs)
        TrackTile(
          track: match.track,
          isCurrent: match.track.id == currentId,
          onTap: widget.upgrading.value ? null : () => _play(match.position),
        ),
      if (results.artists.isNotEmpty) const SectionHeader('Artistas'),
      for (final artist in results.artists)
        ArtistTile(artist: artist, onTap: () => _openArtist(artist.key)),
      if (results.albums.isNotEmpty) const SectionHeader('Álbumes'),
      for (final match in results.albums) _albumTile(match),
    ];
  }

  Widget _albumTile(AlbumMatch match) {
    return ListTile(
      leading: SizedBox.square(
        dimension: 48,
        child: CoverImage(
          path: match.album.coverPath,
          size: 48,
          placeholder: const Icon(Icons.album),
        ),
      ),
      title: Text(
        match.album.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      subtitle: Text(
        match.artist.name,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
      ),
      onTap: () => _openArtist(match.artist.key, album: match.album.name),
    );
  }

  void _play(int position) {
    _focus.unfocus();
    widget.audioService.playQueue(position);
  }

  void _openArtist(String key, {String? album}) {
    // Al volver no se debe reabrir el teclado sobre los resultados.
    _focus.unfocus();
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => ArtistScreen(
          artistKey: key,
          initialAlbum: album,
          audioService: widget.audioService,
          tracks: widget.tracks,
          upgrading: widget.upgrading,
          tagEditor: widget.tagEditor,
        ),
      ),
    );
  }
}
