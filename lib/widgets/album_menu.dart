import 'package:flutter/material.dart';

import '../models/artist_catalog.dart';
import '../screens/tag_fix_screen.dart';
import '../services/tag_editor.dart';

enum _Action { fix, restore }

/// Tag actions of one album.
class AlbumMenu extends StatelessWidget {
  final TagEditor editor;
  final String? artist;
  final AlbumEntry album;
  final bool enabled;

  const AlbumMenu({
    super.key,
    required this.editor,
    required this.artist,
    required this.album,
    this.enabled = true,
  });

  @override
  Widget build(BuildContext context) {
    return PopupMenuButton<_Action>(
      tooltip: 'Opciones del álbum',
      enabled: enabled,
      onSelected: (action) => switch (action) {
        _Action.fix => _fix(context),
        _Action.restore => _restore(context),
      },
      itemBuilder: (context) => const [
        PopupMenuItem(value: _Action.fix, child: Text('Corregir etiquetas')),
        PopupMenuItem(
          value: _Action.restore,
          child: Text('Restaurar etiquetas originales'),
        ),
      ],
    );
  }

  Future<void> _fix(BuildContext context) => Navigator.of(context).push(
    MaterialPageRoute<void>(
      builder: (_) => TagFixScreen(
        editor: editor,
        tracks: album.tracks,
        artist: artist,
        album: album.isNamed ? album.name : null,
      ),
    ),
  );

  Future<void> _restore(BuildContext context) async {
    // El menu puede desaparecer al cambiar el nombre del album.
    final messenger = ScaffoldMessenger.of(context);
    final songs = album.tracks;
    final confirmed = await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Restaurar etiquetas originales'),
        content: Text(
          'Se volverán a leer las etiquetas de los archivos de "${album.name}" '
          'y se perderán las correcciones.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(context, false),
            child: const Text('Cancelar'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(context, true),
            child: const Text('Restaurar'),
          ),
        ],
      ),
    );
    if (confirmed != true) return;

    String message;
    try {
      final skipped = await editor.restore(songs);
      message = skipped == 0
          ? 'Etiquetas restauradas.'
          : 'No se pudo leer el archivo de $skipped canción(es).';
    } catch (error) {
      debugPrint('Restore failed: $error');
      message = 'No se pudieron restaurar las etiquetas.';
    }
    messenger.showSnackBar(SnackBar(content: Text(message)));
  }
}
