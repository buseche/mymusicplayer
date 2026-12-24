import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mymusicplayer/services/device_media.dart';

class FakeMedia extends Fake implements DeviceMedia {
  bool granted = true;
  AudioAccess answer = AudioAccess.granted;
  int requests = 0;
  int settingsOpened = 0;
  List<String> volumes = [];
  List<DeviceAudio> files = [];

  /// Successive answers, used before falling back to the fields above.
  final grantedAnswers = <bool>[];
  final volumeAnswers = <List<String>>[];

  @override
  Future<bool> hasPermission() async =>
      grantedAnswers.isEmpty ? granted : grantedAnswers.removeAt(0);

  @override
  Future<AudioAccess> requestPermission() async {
    requests++;
    if (answer == AudioAccess.granted) granted = true;
    return answer;
  }

  @override
  Future<void> openSettings() async => settingsOpened++;

  @override
  Future<List<String>> mountedVolumes() async =>
      volumeAnswers.isEmpty ? volumes : volumeAnswers.removeAt(0);

  @override
  Future<List<DeviceAudio>> audioFiles() async => files;

  /// Lists [file] as MediaStore would.
  void index(File file, {bool isMusic = true}) => files = [
    ...files,
    DeviceAudio(path: file.path, size: file.lengthSync(), isMusic: isMusic),
  ];
}
