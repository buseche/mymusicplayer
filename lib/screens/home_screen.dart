import 'package:flutter/material.dart';
import 'info_screen.dart';
import '../models/audio_folder.dart';
import '../models/audio_track.dart';
import '../models/picked_audio.dart';
import '../services/audio_player_service.dart';
import '../services/device_media.dart';
import '../services/library_service.dart';
import '../services/musicbrainz_client.dart';
import '../services/tag_editor.dart';
import '../widgets/artists_tab.dart';
import '../widgets/player_bar.dart';
import '../widgets/progress_banner.dart';
import '../widgets/songs_tab.dart';
import 'folder_picker_screen.dart';
import 'search_screen.dart';

class HomeScreen extends StatefulWidget {
  final AudioPlayerService audioService;
  final LibraryService? library;
  final DeviceMedia? media;
  final MusicBrainzClient? musicBrainz;

  const HomeScreen({
    super.key,
    required this.audioService,
    this.library,
    this.media,
    this.musicBrainz,
  });

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final ValueNotifier<List<AudioTrack>> _tracks = ValueNotifier(const []);
  late final DeviceMedia _media = widget.media ?? DeviceMedia();
  late final LibraryService _library =
      widget.library ?? LibraryService(media: _media);

  late final TagEditor _tagEditor = TagEditor(
    library: _library,
    musicBrainz: widget.musicBrainz ?? MusicBrainzClient.shared,
    onChanged: _refreshTracks,
  );

  // Upgrading and migrating move files, so playback and import wait.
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
    await _maintain(() async {
      await _refreshTracks(updatePlaylist: false);
      await _library.upgradePendingTracks(
        onProgress: (done, total) =>
            _showProgress('Actualizando biblioteca', done, total),
      );
    });
    await _maintain(() => _library.syncWithDevice(onProgress: _showMigration));
    await _finishMaintenance();
  }

  Future<void> _maintain(Future<void> Function() step) async {
    try {
      await step();
    } catch (error) {
      debugPrint('Library maintenance failed: $error');
    }
  }

  Future<void> _finishMaintenance() async {
    if (!mounted) return;
    setState(() {
      _upgrading.value = false;
      _progress = null;
    });
    await _refreshTracks();
  }

  void _showMigration(int done, int total) =>
      _showProgress('Liberando espacio', done, total);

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
      if (await _ensureAccess()) message = await _chooseAndImport();
    } catch (error) {
      debugPrint('Import failed: $error');
      message = 'No se pudieron importar los archivos.';
    }

    if (!mounted) return;
    setState(() {
      _importing = false;
      _progress = null;
    });
    if (message != null) _notify(message);
  }

  Future<bool> _ensureAccess() async {
    if (await _media.hasPermission()) return true;

    final access = await _media.requestPermission();
    if (!mounted) return false;
    if (access != AudioAccess.granted) {
      _notify(
        'Se necesita permiso para leer tu música.',
        action: access == AudioAccess.blocked
            ? SnackBarAction(label: 'Ajustes', onPressed: _media.openSettings)
            : null,
      );
      return false;
    }

    // Con el permiso recien dado las copias antiguas ya se pueden sustituir.
    setState(() => _upgrading.value = true);
    await _maintain(
      () => _library.migratePrivateCopies(onProgress: _showMigration),
    );
    await _finishMaintenance();
    return mounted;
  }

  Future<String?> _chooseAndImport() async {
    final folders = groupByFolder(await _media.audioFiles());
    if (!mounted) return null;
    if (folders.isEmpty) return 'No se encontró música en el dispositivo.';

    final paths = await Navigator.of(context).push(
      MaterialPageRoute<List<String>>(
        builder: (_) => FolderPickerScreen(folders: folders),
      ),
    );
    if (paths == null || !mounted) return null;

    final now = DateTime.now().millisecondsSinceEpoch;
    final result = await _library.importFiles([
      for (final path in paths)
        PickedAudioCandidate.fromPath(path, createdAtMs: now),
    ], onProgress: (done, total) => _showProgress('Importando', done, total));
    await _refreshTracks();
    return _describe(result);
  }

  void _notify(String message, {SnackBarAction? action}) {
    ScaffoldMessenger.of(
      context,
    ).showSnackBar(SnackBar(content: Text(message), action: action));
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
              icon: const Icon(Icons.info_outline),
              tooltip: 'Información',
              onPressed: () => Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const InfoScreen()),
              ),
            ),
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
