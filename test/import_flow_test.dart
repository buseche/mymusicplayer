import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mymusicplayer/models/audio_track.dart';
import 'package:mymusicplayer/models/picked_audio.dart';
import 'package:mymusicplayer/screens/home_screen.dart';
import 'package:mymusicplayer/services/audio_player_service.dart';
import 'package:mymusicplayer/services/device_media.dart';
import 'package:mymusicplayer/services/library_service.dart';

import 'support/fake_media.dart';
import 'support/fake_player.dart';

class _FakeLibrary extends Fake implements LibraryService {
  final imported = <PickedAudioCandidate>[];
  int migrations = 0;

  @override
  Future<List<AudioTrack>> getTracks() async => const [];

  @override
  Future<void> upgradePendingTracks({ProgressCallback? onProgress}) async {}

  @override
  Future<void> syncWithDevice({ProgressCallback? onProgress}) async {}

  @override
  Future<void> migratePrivateCopies({ProgressCallback? onProgress}) async =>
      migrations++;

  @override
  Future<ImportResult> importFiles(
    List<PickedAudioCandidate> candidates, {
    ProgressCallback? onProgress,
  }) async {
    imported.addAll(candidates);
    return ImportResult(added: candidates.length);
  }
}

void main() {
  late FakeMedia media;
  late _FakeLibrary library;

  Future<void> add(WidgetTester tester) async {
    await tester.pumpWidget(
      MaterialApp(
        home: HomeScreen(
          audioService: AudioPlayerService(player: FakePlayer()),
          library: library,
          media: media,
        ),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.byIcon(Icons.add));
    await tester.pumpAndSettle();
  }

  setUp(() {
    library = _FakeLibrary();
    media = FakeMedia()
      ..files = const [
        DeviceAudio(path: '/s/Music/Mi tema.mp3', size: 1, isMusic: true),
        DeviceAudio(path: '/s/Download/otro.mp3', size: 1, isMusic: true),
      ];
  });

  testWidgets('imports only the chosen folders', (tester) async {
    await add(tester);
    await tester.tap(find.text('Music'));
    await tester.pump();
    await tester.tap(find.byType(FilledButton));
    await tester.pumpAndSettle();

    expect(library.imported.map((c) => (c.title, c.filePath)), [
      ('Mi tema', '/s/Music/Mi tema.mp3'),
    ]);
    expect(find.text('Se agregaron 1 archivo(s).'), findsOneWidget);
    expect(library.migrations, 0);
  });

  testWidgets('migrates as soon as permission is granted', (tester) async {
    media.granted = false;

    await add(tester);

    expect(library.migrations, 1);
    expect(find.text('Elegir carpetas'), findsOneWidget);
  });

  testWidgets('explains a denied permission', (tester) async {
    media
      ..granted = false
      ..answer = AudioAccess.denied;

    await add(tester);

    expect(find.text('Elegir carpetas'), findsNothing);
    expect(
      find.text('Se necesita permiso para leer tu música.'),
      findsOneWidget,
    );
    expect(find.text('Ajustes'), findsNothing);
  });

  testWidgets('offers the settings when permission is blocked', (tester) async {
    media
      ..granted = false
      ..answer = AudioAccess.blocked;

    await add(tester);
    await tester.tap(find.text('Ajustes'));

    expect(media.settingsOpened, 1);
  });

  testWidgets('says when the device has no music', (tester) async {
    media.files = [];

    await add(tester);

    expect(
      find.text('No se encontró música en el dispositivo.'),
      findsOneWidget,
    );
  });
}
