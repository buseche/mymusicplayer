import 'package:file_picker/file_picker.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mymusicplayer/services/audio_picker_service.dart';

final class _FakeFile extends PlatformFile {
  _FakeFile(this.path);

  @override
  final String? path;

  @override
  dynamic noSuchMethod(Invocation invocation) => super.noSuchMethod(invocation);
}

class _FakePicker extends FilePickerPlatform {
  _FakePicker(this.files);

  final List<PlatformFile> files;

  @override
  Future<List<PlatformFile>> pickFiles({
    String? dialogTitle,
    String? initialDirectory,
    FileType type = FileType.any,
    List<String>? allowedExtensions,
    Function(FilePickerStatus)? onFileLoading,
    int compressionQuality = 0,
    AndroidOptions androidOptions = const AndroidOptions(),
    DarwinOptions darwinOptions = const DarwinOptions(),
    WindowsOptions windowsOptions = const WindowsOptions(),
    LinuxOptions linuxOptions = const LinuxOptions(),
    WebOptions webOptions = const WebOptions(),
  }) async => files;
}

Future<List<PickedAudioCandidate>> _pick(List<String?> paths) {
  FilePickerPlatform.instance = _FakePicker([
    for (final path in paths) _FakeFile(path),
  ]);
  return AudioPickerService().pickAudioFiles();
}

void main() {
  test('maps every picked file to a candidate', () async {
    final result = await _pick(['/music/one.mp3', '/music/two.flac']);

    expect(result.map((c) => c.title), ['one', 'two']);
    expect(result.map((c) => c.filePath), [
      '/music/one.mp3',
      '/music/two.flac',
    ]);
  });

  test('returns an empty list when the selection is cancelled', () async {
    expect(await _pick([]), isEmpty);
  });

  test('skips files without a local path', () async {
    final result = await _pick([null, '', '/music/one.mp3']);

    expect(result.map((c) => c.title), ['one']);
  });
}
