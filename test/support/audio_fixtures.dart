import 'dart:convert';
import 'dart:typed_data';

const List<int> pngBytes = [
  0x89,
  0x50,
  0x4E,
  0x47,
  0x0D,
  0x0A,
  0x1A,
  0x0A,
  0x00,
  0x00,
  0x00,
  0x0D,
  0x49,
  0x48,
  0x44,
  0x52,
  0x00,
  0x00,
  0x00,
  0x01,
  0x00,
  0x00,
  0x00,
  0x01,
  0x08,
  0x06,
  0x00,
  0x00,
  0x00,
  0x1F,
  0x15,
  0xC4,
  0x89,
  0x00,
  0x00,
  0x00,
  0x0A,
  0x49,
  0x44,
  0x41,
  0x54,
  0x78,
  0x9C,
  0x63,
  0x00,
  0x01,
  0x00,
  0x00,
  0x05,
  0x00,
  0x01,
  0x0D,
  0x0A,
  0x2D,
  0xB4,
  0x00,
  0x00,
  0x00,
  0x00,
  0x49,
  0x45,
  0x4E,
  0x44,
  0xAE,
  0x42,
  0x60,
  0x82,
];

/// MPEG1 Layer III, 128 kbps, 44.1 kHz: 417 bytes per frame.
List<int> _mpegFrames(int count, int seed) => [
  for (var i = 0; i < count; i++) ...[
    0xFF,
    0xFB,
    0x90,
    0x00,
    ...List<int>.filled(413, seed),
  ],
];

List<int> _frame(String id, List<int> body) => [
  ...ascii.encode(id),
  ...(ByteData(4)..setUint32(0, body.length)).buffer.asUint8List(),
  0,
  0,
  ...body,
];

List<int> _text(String id, String value) =>
    _frame(id, [0, ...latin1.encode(value)]);

/// Builds a small ID3v2.3 MP3. [seed] changes the audio payload, so two files
/// with different seeds have different content hashes.
Uint8List mp3Bytes({
  String? title,
  String? artist,
  String? albumArtist,
  String? album,
  String? year,
  String? track,
  String? disc,
  bool cover = false,
  int seed = 0,
}) {
  final frames = <int>[
    if (title != null) ..._text('TIT2', title),
    if (artist != null) ..._text('TPE1', artist),
    if (albumArtist != null) ..._text('TPE2', albumArtist),
    if (album != null) ..._text('TALB', album),
    if (year != null) ..._text('TYER', year),
    if (track != null) ..._text('TRCK', track),
    if (disc != null) ..._text('TPOS', disc),
    if (cover)
      ..._frame('APIC', [
        0,
        ...ascii.encode('image/png'),
        0,
        3,
        0,
        ...pngBytes,
      ]),
  ];
  final size = frames.length;

  return Uint8List.fromList([
    if (size > 0) ...[
      ...ascii.encode('ID3'),
      3,
      0,
      0,
      (size >> 21) & 0x7F,
      (size >> 14) & 0x7F,
      (size >> 7) & 0x7F,
      size & 0x7F,
      ...frames,
    ],
    ..._mpegFrames(40, seed),
  ]);
}
