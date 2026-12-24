import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mymusicplayer/services/device_media.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const permissions = MethodChannel('flutter.baseflow.com/permissions/methods');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  late List<MethodCall> calls;

  void phone({required int sdk, int status = 1}) {
    messenger.setMockMethodCallHandler(
      DeviceMedia.channel,
      (call) async => switch (call.method) {
        'sdkInt' => sdk,
        'mountedVolumes' => ['/storage/emulated/0'],
        'audioFiles' => [
          {'path': '/storage/emulated/0/a.mp3', 'size': 7, 'isMusic': true},
        ],
        _ => null,
      },
    );
    messenger.setMockMethodCallHandler(permissions, (call) async {
      calls.add(call);
      return call.method == 'checkPermissionStatus'
          ? status
          : {for (final id in call.arguments as List) id: status};
    });
  }

  setUp(() => calls = []);

  test('asks for the audio permission from Android 13', () async {
    phone(sdk: 36);

    expect(await DeviceMedia().hasPermission(), isTrue);
    expect(calls.single.arguments, 33);
  });

  test('asks for the storage permission before Android 13', () async {
    phone(sdk: 30, status: 0);

    expect(await DeviceMedia().requestPermission(), AudioAccess.denied);
    expect(calls.single.arguments, [15]);
  });

  test('reports a permanently denied permission', () async {
    phone(sdk: 36, status: 4);

    expect(await DeviceMedia().requestPermission(), AudioAccess.blocked);
  });

  test('reads volumes and audio files from the platform', () async {
    phone(sdk: 36);

    final file = (await DeviceMedia().audioFiles()).single;

    expect(await DeviceMedia().mountedVolumes(), ['/storage/emulated/0']);
    expect(
      (file.path, file.size, file.isMusic),
      ('/storage/emulated/0/a.mp3', 7, true),
    );
  });
}
