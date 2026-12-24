import 'dart:io';

import 'package:flutter_test/flutter_test.dart';

String _read(String path) =>
    File('android/app/src/main/$path').readAsStringSync();

void main() {
  test('manifest declares the playback service and its permissions', () {
    final manifest = _read('AndroidManifest.xml');

    for (final entry in [
      'android.permission.WAKE_LOCK',
      'android.permission.FOREGROUND_SERVICE"',
      'android.permission.FOREGROUND_SERVICE_MEDIA_PLAYBACK',
      'com.ryanheise.audioservice.AudioService"',
      'android:foregroundServiceType="mediaPlayback"',
      'com.ryanheise.audioservice.MediaButtonReceiver',
    ]) {
      expect(manifest, contains(entry));
    }
  });

  test('the activity shares the engine with the service', () {
    final activity = _read('kotlin/com/example/mymusicplayer/MainActivity.kt');

    expect(activity, contains('AudioServiceActivity()'));
  });

  test('notification icons survive resource shrinking', () {
    final keep = _read('res/raw/keep.xml');

    expect(keep, contains('@drawable/ic_notification'));
    expect(keep, contains('@drawable/audio_service_*'));
    expect(_read('res/drawable/ic_notification.xml'), contains('<vector'));
  });
}
