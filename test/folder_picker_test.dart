import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mymusicplayer/models/audio_folder.dart';
import 'package:mymusicplayer/screens/folder_picker_screen.dart';
import 'package:mymusicplayer/services/device_media.dart';

DeviceAudio _audio(String path, {bool isMusic = true}) =>
    DeviceAudio(path: path, size: 1, isMusic: isMusic);

void main() {
  final folders = groupByFolder([
    _audio('/s/Music/b.mp3'),
    _audio('/s/Music/a.mp3'),
    _audio('/s/Download/c.mp3'),
    _audio('/s/Ringtones/d.mp3', isMusic: false),
  ]);

  test('groups the music by folder, sorted by name', () {
    expect(folders.map((f) => f.name), ['Download', 'Music']);
    expect(folders.last.files, ['/s/Music/b.mp3', '/s/Music/a.mp3']);
  });

  testWidgets('returns the files of the checked folders', (tester) async {
    List<String>? chosen;
    await tester.pumpWidget(
      MaterialApp(
        home: Builder(
          builder: (context) => TextButton(
            onPressed: () async => chosen = await Navigator.of(context).push(
              MaterialPageRoute(
                builder: (_) => FolderPickerScreen(folders: folders),
              ),
            ),
            child: const Text('open'),
          ),
        ),
      ),
    );
    await tester.tap(find.text('open'));
    await tester.pumpAndSettle();

    FilledButton button() => tester.widget(find.byType(FilledButton));
    expect(button().onPressed, isNull);
    expect(find.text('1 canción · /s/Download'), findsOneWidget);
    expect(find.text('2 canciones · /s/Music'), findsOneWidget);

    await tester.tap(find.text('Music'));
    await tester.pump();
    expect(find.text('Agregar (2)'), findsOneWidget);
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();

    expect(chosen, ['/s/Music/b.mp3', '/s/Music/a.mp3']);
  });
}
