import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import '../models/audio_track.dart';
import '../services/audio_player_service.dart';
import '../db/database_helper.dart';
import '../services/audio_picker_service.dart';

class HomeScreen extends StatefulWidget {
  final AudioPlayerService audioService;

  const HomeScreen({super.key, required this.audioService});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final List<AudioTrack> _tracks = [];
  final AudioPickerService _pickerService = AudioPickerService();

  @override
  void initState() {
    super.initState();
    _refreshTracks();
    widget.audioService.setPlaylist(_tracks);
  }

  Future<void> _refreshTracks() async {
    final tracks = await DatabaseHelper.instance.getTracks();
    if (!mounted) return;

    setState(() {
      _tracks
        ..clear()
        ..addAll(tracks);
    });
    widget.audioService.setPlaylist(_tracks);
  }


  Future<void> _importAudioFiles() async {
    final picked = await _pickerService.pickAudioFiles();
    if (picked.isEmpty) return;

    final insertedCount = await DatabaseHelper.instance.insertTracks(picked);
    await _refreshTracks();

    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(
        content: Text(
          insertedCount > 0
              ? 'Se agregaron $insertedCount archivo(s) al índice.'
              : 'Esos archivos ya estaban indexados.',
        ),
      ),
    );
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
            onPressed: _importAudioFiles,
          ),
        ],
      ),
      body: _tracks.isEmpty
          ? const Center(child: Text('No hay audios indexados aún.'))
          : ValueListenableBuilder<int?>(
              valueListenable: widget.audioService.currentIndex,
              builder: (context, activeIndex, _) {
                return ListView.builder(
                  itemCount: _tracks.length,
                  itemBuilder: (context, index) {
                    final track = _tracks[index];
                    final isCurrent = index == activeIndex;

                    return ListTile(
                      leading: Icon(
                        isCurrent ? Icons.graphic_eq : Icons.music_note,
                        color: isCurrent ? Colors.indigo : null,
                      ),
                      title: Text(
                        track.title,
                        style: TextStyle(
                          fontWeight: isCurrent ? FontWeight.bold : null,
                        ),
                      ),
                      onTap: () => widget.audioService.playAt(index),
                    );
                  },
                );
              },
            ),
      bottomNavigationBar: _PlayerBar(audioService: widget.audioService),
    );
  }
}

class _PlayerBar extends StatelessWidget {
  final AudioPlayerService audioService;

  const _PlayerBar({required this.audioService});

  @override
  Widget build(BuildContext context) {
    return Material(
      elevation: 8,
      // Material queda fuera de SafeArea para pintar tambien detras de la barra del sistema.
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
          child: Row(
            children: [
              Expanded(
                child: ValueListenableBuilder<int?>(
                  valueListenable: audioService.currentIndex,
                  builder: (context, _, __) {
                    final title =
                        audioService.currentTrack?.title ?? 'Sin reproducción';
                    return Text(
                      title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    );
                  },
                ),
              ),
              IconButton(
                icon: const Icon(Icons.skip_previous),
                onPressed: audioService.previous,
              ),
              StreamBuilder<PlayerState>(
                stream: audioService.playerStateStream,
                builder: (context, snapshot) {
                  final playing = snapshot.data?.playing ?? false;
                  return IconButton(
                    icon: Icon(playing ? Icons.pause_circle : Icons.play_circle),
                    iconSize: 36,
                    onPressed: audioService.togglePlayPause,
                  );
                },
              ),
              IconButton(
                icon: const Icon(Icons.skip_next),
                onPressed: audioService.next,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
