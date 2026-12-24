import 'package:flutter/material.dart';
import '../models/audio_track.dart';
import '../services/audio_player_service.dart';
import '../services/audio_picker_service.dart';
import '../services/library_service.dart';
import '../widgets/player_bar.dart';
import '../widgets/progress_banner.dart';
import '../widgets/track_tile.dart';

class HomeScreen extends StatefulWidget {
  final AudioPlayerService audioService;
  final LibraryService? library;

  const HomeScreen({super.key, required this.audioService, this.library});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final List<AudioTrack> _tracks = [];
  final AudioPickerService _pickerService = AudioPickerService();
  late final LibraryService _library = widget.library ?? LibraryService();

  // Upgrading moves files, so playback and import wait until it finishes.
  bool _upgrading = true;
  bool _importing = false;
  ProgressBanner? _progress;

  @override
  void initState() {
    super.initState();
    _startUp();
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
      _upgrading = false;
      _progress = null;
    });
    await _refreshTracks();
  }

  Future<void> _refreshTracks({bool updatePlaylist = true}) async {
    final tracks = await _library.getTracks();
    if (!mounted) return;

    setState(() {
      _tracks
        ..clear()
        ..addAll(tracks);
    });
    if (updatePlaylist) widget.audioService.setPlaylist(_tracks);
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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        title: const Text('MyMusicPlayer'),
        actions: [
          IconButton(
            icon: const Icon(Icons.add),
            tooltip: 'Importar audio',
            onPressed: _upgrading || _importing ? null : _importAudioFiles,
          ),
        ],
      ),
      body: Column(
        children: [
          ?_progress,
          Expanded(child: _buildList()),
        ],
      ),
      bottomNavigationBar: PlayerBar(audioService: widget.audioService),
    );
  }

  Widget _buildList() {
    if (_tracks.isEmpty) {
      return const Center(child: Text('No hay audios indexados aún.'));
    }

    return ValueListenableBuilder<int?>(
      valueListenable: widget.audioService.currentIndex,
      builder: (context, activeIndex, _) {
        return ListView.builder(
          itemCount: _tracks.length,
          itemBuilder: (context, index) => TrackTile(
            track: _tracks[index],
            isCurrent: index == activeIndex,
            onTap: _upgrading ? null : () => widget.audioService.playAt(index),
          ),
        );
      },
    );
  }
}
