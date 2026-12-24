import 'package:flutter/material.dart';

import '../models/audio_track.dart';
import '../models/release.dart';
import '../models/tag_cleanup.dart';
import '../models/tag_matcher.dart';
import '../services/musicbrainz_client.dart';
import '../services/tag_editor.dart';
import '../widgets/release_picker.dart';
import '../widgets/tag_preview.dart';

/// Looks an album up and previews the changes; nothing is written until the
/// user confirms.
class TagFixScreen extends StatefulWidget {
  final TagEditor editor;
  final List<AudioTrack> tracks;
  final String? artist;

  /// Null for loose songs, which have no album to search until one is typed.
  final String? album;

  const TagFixScreen({
    super.key,
    required this.editor,
    required this.tracks,
    this.artist,
    this.album,
  });

  @override
  State<TagFixScreen> createState() => _TagFixScreenState();
}

class _TagFixScreenState extends State<TagFixScreen> {
  late final _artist = TextEditingController(text: widget.artist);
  late final _album = TextEditingController(
    text: widget.album == null ? '' : searchAlbum(widget.album!),
  );

  List<ReleaseSummary> _releases = const [];
  ReleaseSummary? _release;
  List<TrackProposal> _proposals = const [];
  final Set<int> _selected = {};
  bool _busy = false;
  String? _message;

  @override
  void initState() {
    super.initState();
    if (widget.album == null) {
      _message = 'Escribe el nombre del álbum al que pertenecen y busca.';
    } else {
      _search();
    }
  }

  @override
  void dispose() {
    _artist.dispose();
    _album.dispose();
    super.dispose();
  }

  Future<void> _search() => _run(() async {
    final album = cleanTag(_album.text);
    if (album == null) {
      _message = 'Escribe el nombre del álbum.';
      return;
    }
    _releases = const [];
    _release = null;
    _proposals = const [];
    _releases = await widget.editor.search(
      artist: _artist.text,
      album: album,
      trackCount: widget.tracks.length,
    );
    if (_releases.isEmpty) {
      _message = 'No se encontró ese álbum en MusicBrainz.';
      return;
    }
    await _load(_releases.first);
  });

  Future<void> _load(ReleaseSummary summary) async {
    final release = await widget.editor.load(summary.id);
    _release = summary;
    _proposals = proposeTags(widget.tracks, release);
    _selected
      ..clear()
      // Las dudosas solo se aplican si el usuario las marca.
      ..addAll([
        for (final p in _proposals)
          if (p.changes && p.confidence == MatchConfidence.confident)
            p.track.id,
      ]);
  }

  Future<void> _run(Future<void> Function() action) async {
    setState(() {
      _busy = true;
      _message = null;
    });
    try {
      await action();
    } on MusicBrainzException catch (error) {
      _message = error.message;
    } catch (error) {
      debugPrint('Tag correction failed: $error');
      _message = 'No se pudieron corregir las etiquetas.';
    }
    if (mounted) setState(() => _busy = false);
  }

  Future<void> _chooseRelease() async {
    final chosen = await showReleasePicker(context, _releases, _release?.id);
    if (chosen != null && mounted) await _run(() => _load(chosen));
  }

  Future<void> _apply() => _run(() async {
    final messenger = ScaffoldMessenger.of(context);
    final navigator = Navigator.of(context);
    await widget.editor.apply([
      for (final p in _proposals)
        if (_selected.contains(p.track.id)) p,
    ]);
    messenger.showSnackBar(
      const SnackBar(content: Text('Etiquetas corregidas.')),
    );
    if (mounted) navigator.pop();
  });

  @override
  Widget build(BuildContext context) {
    final message = _message;

    return Scaffold(
      appBar: AppBar(title: const Text('Corregir etiquetas')),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 16),
        children: [
          _searchForm(),
          if (_busy) const LinearProgressIndicator(),
          if (message != null)
            Padding(padding: const EdgeInsets.all(16), child: Text(message)),
          if (_release case final release?) ...[
            ListTile(
              title: Text('${release.title} · ${release.artist}'),
              subtitle: Text(describeRelease(release)),
              trailing: TextButton(
                onPressed: _busy || _releases.length < 2
                    ? null
                    : _chooseRelease,
                child: const Text('Cambiar edición'),
              ),
            ),
            const Divider(),
            for (final proposal in _proposals)
              TagPreview(
                proposal: proposal,
                selected: _selected.contains(proposal.track.id),
                onChanged: _busy
                    ? null
                    : (selected) => setState(() {
                        selected
                            ? _selected.add(proposal.track.id)
                            : _selected.remove(proposal.track.id);
                      }),
              ),
          ],
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: FilledButton(
            onPressed: _busy || _selected.isEmpty || _release == null
                ? null
                : _apply,
            child: Text('Aplicar (${_selected.length})'),
          ),
        ),
      ),
    );
  }

  Widget _searchForm() {
    Widget field(TextEditingController controller, String label) => TextField(
      controller: controller,
      decoration: InputDecoration(labelText: label),
      textInputAction: TextInputAction.search,
      onSubmitted: (_) {
        if (!_busy) _search();
      },
    );

    return Padding(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          field(_artist, 'Artista'),
          field(_album, 'Álbum'),
          TextButton.icon(
            onPressed: _busy ? null : _search,
            icon: const Icon(Icons.search),
            label: const Text('Buscar'),
          ),
        ],
      ),
    );
  }
}
