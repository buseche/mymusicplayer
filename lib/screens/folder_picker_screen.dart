import 'package:flutter/material.dart';

import '../models/audio_folder.dart';

/// Lets the user choose which folders to index; pops with their files.
class FolderPickerScreen extends StatefulWidget {
  final List<AudioFolder> folders;

  const FolderPickerScreen({super.key, required this.folders});

  @override
  State<FolderPickerScreen> createState() => _FolderPickerScreenState();
}

class _FolderPickerScreenState extends State<FolderPickerScreen> {
  final Set<String> _checked = {};

  List<String> get _files => [
    for (final folder in widget.folders)
      if (_checked.contains(folder.path)) ...folder.files,
  ];

  @override
  Widget build(BuildContext context) {
    final files = _files;

    return Scaffold(
      appBar: AppBar(title: const Text('Elegir carpetas')),
      body: ListView.builder(
        itemCount: widget.folders.length,
        itemBuilder: (context, index) => _tile(widget.folders[index]),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 8),
          child: FilledButton(
            onPressed: files.isEmpty
                ? null
                : () => Navigator.of(context).pop(files),
            child: Text(
              files.isEmpty ? 'Agregar' : 'Agregar (${files.length})',
            ),
          ),
        ),
      ),
    );
  }

  Widget _tile(AudioFolder folder) {
    final count = folder.files.length;

    return CheckboxListTile(
      value: _checked.contains(folder.path),
      title: Text(folder.name),
      subtitle: Text(
        '$count ${count == 1 ? 'canción' : 'canciones'} · ${folder.path}',
      ),
      onChanged: (checked) => setState(() {
        checked! ? _checked.add(folder.path) : _checked.remove(folder.path);
      }),
    );
  }
}
