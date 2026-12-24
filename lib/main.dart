import 'package:flutter/material.dart';
import 'services/audio_player_service.dart';
import 'services/media_controls.dart';
import 'screens/home_screen.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // Vive tanto como el motor de Flutter: el audio sigue aunque se cierre la
  // pantalla, por eso ningun widget lo libera.
  final audioService = AudioPlayerService();
  try {
    await startMediaControls(audioService);
  } catch (error) {
    debugPrint('Media controls unavailable: $error');
  }
  runApp(MyMusicPlayerApp(audioService: audioService));
}

class MyMusicPlayerApp extends StatelessWidget {
  final AudioPlayerService audioService;

  const MyMusicPlayerApp({super.key, required this.audioService});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MyMusicPlayer',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
      home: HomeScreen(audioService: audioService),
    );
  }
}
