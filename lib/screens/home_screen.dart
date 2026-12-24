import 'package:flutter/material.dart';
import '../models/audio_track.dart';
import '../services/audio_player_service.dart';
import '../services/audio_picker_service.dart';
import '../services/library_service.dart';
import '../services/musicbrainz_client.dart';
import '../services/tag_editor.dart';
import '../widgets/artists_tab.dart';
import '../widgets/player_bar.dart';
import '../widgets/progress_banner.dart';
import '../widgets/songs_tab.dart';
import 'search_screen.dart';

class HomeScreen extends StatefulWidget {
  final AudioPlayerService audioService;
  final LibraryService? library;
  final AudioPickerService? picker;
  final MusicBrainzClient? musicBrainz;

  const HomeScreen({
    super.key,
    required this.audioService,
    this.library,
    this.picker,
    this.musicBrainz,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ValueNotifier<List<AudioTrack>> _tracks = ValueNotifier(const []);
  late final AudioPickerService _pickerService =
      widget.picker ?? AudioPickerService();
  late final LibraryService _library = widget.library ?? LibraryService();

  late final TagEditor _tagEditor = TagEditor(
    library: _library,
    musicBrainz: widget.musicBrainz ?? MusicBrainzClient.shared,
    onChanged: _refreshTracks,
  );

  // Upgrading moves files, so playback and import wait until it finishes.
  final ValueNotifier<bool> _upgrading = ValueNotifier(true);
  bool _importing = false;
  ProgressBanner? _progress;

  @override
  void initState() {
    super.initState();
    _startUp();
  }

  @override
  void dispose() {
    _tracks.dispose();
    _upgrading.dispose();
    super.dispose();
  }

  Future<void> _startUp() async {
    try {
      await _refreshTracks(updatePlaylist: false);
      await _library.upgradePendingTracks(
        onProgress: (done, total) =>
            _showProgress('Actualizando biblioteca', done, total),
      );
    } catch (error) {
      debugPrint('Library upgrade failed: $error');
    }
    if (!mounted) return;
    setState(() {
      _upgrading.value = false;
      _progress = null;
    });
    await _refreshTracks();
  }

  Future<void> _refreshTracks({bool updatePlaylist = true}) async {
    final tracks = await _library.getTracks();
    if (!mounted) return;

    // La cola primero: la pagina de artista se redibuja al cambiar la lista.
    if (updatePlaylist) widget.audioService.setPlaylist(tracks);
    _tracks.value = List.unmodifiable(tracks);
  }

  void _showProgress(String label, [int? done, int? total]) {
    if (!mounted) return;
    setState(() {
      _progress = ProgressBanner(label: label, done: done, total: total);
    });
  }

  Future<void> _importAudioFiles() async {
    setState(() => _importing = true);
    String? message;
    try {
      final picked = await _pickerService.pickAudioFiles(
        onPreparing: () => _showProgress('Preparando archivos'),
      );
      if (picked.isNotEmpty) {
        final result = await _library.importFiles(
          picked,
          onProgress: (done, total) => _showProgress('Importando', done, total),
        );
        await _refreshTracks();
        message = _describe(result);
      }
    } catch (error) {
      debugPrint('Import failed: $error');
      message = 'No se pudieron importar los archivos.';
    }

    if (!mounted) return;
    setState(() {
      _importing = false;
      _progress = null;
    });
    if (message != null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text(message)));
    }
  }

  String _describe(ImportResult result) {
    final parts = [
      if (result.added > 0) 'Se agregaron ${result.added} archivo(s).',
      if (result.duplicates > 0) '${result.duplicates} ya estaban indexados.',
      if (result.failed > 0) '${result.failed} no se pudieron importar.',
    ];
    return parts.join(' ');
  }

  void _openSearch() {
    Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => SearchScreen(
          audioService: widget.audioService,
          tracks: _tracks,
          upgrading: _upgrading,
          tagEditor: _tagEditor,
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: AppBar(
          title: const Text('MyMusicPlayer'),
          actions: [
            IconButton(
              icon: const Icon(Icons.search),
              tooltip: 'Buscar',
              onPressed: _openSearch,
            ),
            IconButton(
              icon: const Icon(Icons.add),
              tooltip: 'Importar audio',
              onPressed: _upgrading.value || _importing
                  ? null
                  : _importAudioFiles,
            ),
          ],
          bottom: const TabBar(
            tabs: [
              Tab(text: 'Canciones'),
              Tab(text: 'Artistas'),
            ],
          ),
        ),
        body: Column(
          children: [
            ?_progress,
            Expanded(
              child: TabBarView(
                children: [
                  SongsTab(
                    audioService: widget.audioService,
                    tracks: _tracks,
                    upgrading: _upgrading,
                  ),
                  ArtistsTab(
                    audioService: widget.audioService,
                    tracks: _tracks,
                    upgrading: _upgrading,
                    tagEditor: _tagEditor,
                  ),
                ],
              ),
            ),
          ],
        ),
        bottomNavigationBar: PlayerBar(audioService: widget.audioService),
      ),
    );
  }
}
