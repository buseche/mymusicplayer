import 'dart:convert';

import 'package:http/http.dart' as http;

const _credit = [
  {'name': 'Ana', 'joinphrase': ''},
];

http.Response jsonResponse(Object body) => http.Response.bytes(
  utf8.encode(jsonEncode(body)),
  200,
  headers: {'content-type': 'application/json'},
);

Map<String, Object?> searchJson({
  List<String> ids = const ['r1'],
  String title = 'Uno',
}) => {
  'releases': [
    for (final id in ids)
      {
        'id': id,
        'score': 100,
        'title': title,
        'status': 'Official',
        'date': '1999-01-02',
        'country': id == 'r1' ? 'GB' : 'US',
        'track-count': 2,
        'artist-credit': _credit,
        'release-group': {'primary-type': 'Album'},
      },
  ],
};

Map<String, Object?> releaseJson({
  String id = 'r1',
  String title = 'Uno',
  String artist = 'Ana',
  List<(String, int?)> songs = const [('Primera', 1000), ('Segunda', null)],
}) => {
  'id': id,
  'title': title,
  'date': '2005',
  'artist-credit': [
    {'name': artist, 'joinphrase': ''},
  ],
  'release-group': {'first-release-date': '1999-01-02'},
  'media': [
    for (var i = 0; i < songs.length; i++)
      {
        'position': i + 1,
        'tracks': [
          {'position': 1, 'title': songs[i].$1, 'length': songs[i].$2},
        ],
      },
  ],
};
