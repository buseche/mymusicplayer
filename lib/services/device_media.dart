import 'package:flutter/services.dart';
import 'package:permission_handler/permission_handler.dart';

enum AudioAccess { granted, denied, blocked }

/// An audio file as MediaStore lists it.
class DeviceAudio {
  final String path;
  final int size;
  final bool isMusic;

  const DeviceAudio({
    required this.path,
    required this.size,
    required this.isMusic,
  });
}

/// The audio stored on the device and the permission to read it.
class DeviceMedia {
  static const channel = MethodChannel('mymusicplayer/media_store');

  Future<bool> hasPermission() async =>
      (await (await _permission()).status).isGranted;

  Future<AudioAccess> requestPermission() async {
    final status = await (await _permission()).request();
    if (status.isGranted) return AudioAccess.granted;
    return status.isPermanentlyDenied || status.isRestricted
        ? AudioAccess.blocked
        : AudioAccess.denied;
  }

  Future<void> openSettings() => openAppSettings();

  /// Roots of the storage volumes that are mounted right now.
  Future<List<String>> mountedVolumes() async =>
      (await channel.invokeListMethod<String>('mountedVolumes'))!;

  Future<List<DeviceAudio>> audioFiles() async => [
    for (final row in (await channel.invokeListMethod<Map>('audioFiles'))!)
      DeviceAudio(
        path: row['path'] as String,
        size: row['size'] as int,
        isMusic: row['isMusic'] as bool,
      ),
  ];

  Future<Permission> _permission() async =>
      (await channel.invokeMethod<int>('sdkInt'))! >= 33
      ? Permission.audio
      : Permission.storage;
}
