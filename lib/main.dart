import 'package:flutter/material.dart';
import 'services/audio_player_service.dart';
import 'screens/home_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MyMusicPlayerApp());
}

class MyMusicPlayerApp extends StatefulWidget {
  const MyMusicPlayerApp({super.key});

  @override
  State<MyMusicPlayerApp> createState() => _MyMusicPlayerAppState();
}

class _MyMusicPlayerAppState extends State<MyMusicPlayerApp> {
  // Instancia única viva mientras la app esté abierta.
  final AudioPlayerService _audioService = AudioPlayerService();

  @override
  void dispose() {
    _audioService.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'MyMusicPlayer',
      theme: ThemeData(
        colorSchemeSeed: Colors.indigo,
        useMaterial3: true,
      ),
      home: HomeScreen(audioService: _audioService),
      
    );
  }
}