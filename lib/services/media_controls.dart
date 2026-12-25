import 'package:audio_service/audio_service.dart';
import 'package:audio_session/audio_session.dart';

import 'audio_player_service.dart';
import 'media_audio_handler.dart';

/// Registers the system media controls for [player].
Future<void> startMediaControls(AudioPlayerService player) async {
  // Con esto just_audio gestiona el foco de audio y pausa al soltar auriculares.
  final session = await AudioSession.instance;
  await session.configure(const AudioSessionConfiguration.music());

  await AudioService.init(
    builder: () => MediaAudioHandler(player),
    config: const AudioServiceConfig(
      androidNotificationChannelId: 'net.bucketcode.mymusicplayer.playback',
      androidNotificationChannelName: 'Reproducción',
      androidNotificationIcon: 'drawable/ic_notification',
      // Android 12+ puede negar el reinicio del servicio en segundo plano
      // (por ejemplo tras una llamada), por eso no se suelta al pausar.
      androidStopForegroundOnPause: false,
      artDownscaleWidth: 512,
      artDownscaleHeight: 512,
    ),
  );
}
