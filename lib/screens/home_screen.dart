import 'package:flutter/material.dart';
import 'package:just_audio/just_audio.dart';
import '../models/audio_track.dart';
import '../services/audio_player_service.dart';

class HomeScreen extends StatefulWidget {
  final AudioPlayerService audioService;

  const HomeScreen({super.key, required this.audioService});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  // Por ahora una lista de ejemplo; después vendrá de SQLite.
  final List<AudioTrack> _tracks = [];

  @override
  void initState() {
    super.initState();
    widget.audioService.setPlaylist(_tracks);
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
            onPressed: () {
              // Aquí irá el file_picker + inserción en SQLite
            },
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
    );
  }
}