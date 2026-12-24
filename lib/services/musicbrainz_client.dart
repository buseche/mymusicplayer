import 'dart:async';
import 'dart:convert';
import 'dart:math';

import 'package:http/http.dart' as http;

import '../models/release.dart';
import '../models/tag_cleanup.dart';

/// A failure with a message ready to be shown to the user.
class MusicBrainzException implements Exception {
  final String message;

  const MusicBrainzException(this.message);

  @override
  String toString() => message;
}

/// Read-only access to https://musicbrainz.org/doc/MusicBrainz_API. Only
/// artist, album and release identifiers ever leave the device.
class MusicBrainzClient {
  MusicBrainzClient({
    http.Client? client,
    DateTime Function()? clock,
    Future<void> Function(Duration)? wait,
  }) : _client = client ?? http.Client(),
       _clock = clock ?? DateTime.now,
       _wait = wait ?? Future<void>.delayed;

  /// The rate limit is per device, so the app shares one client.
  static final MusicBrainzClient shared = MusicBrainzClient();

  static const _userAgent = 'MyMusicPlayer/1.0 (personal app)';
  // El limite es de una peticion por segundo; el margen cubre la red.
  static const _spacing = Duration(milliseconds: 1100);
  static const _timeout = Duration(seconds: 15);
  static const _attempts = 4;

  final http.Client _client;
  final DateTime Function() _clock;
  final Future<void> Function(Duration) _wait;

  Future<void> _turn = Future.value();
  DateTime? _lastRequest;

  /// Editions of [album]; widens the search until something is found.
  Future<List<ReleaseSummary>> searchReleases({
    String? artist,
    required String album,
  }) async {
    final release = 'release:${_quoted(album)}';
    final queries = {
      if (artist != null) ...[
        '$release AND artist:${_quoted(artist)}',
        '$release AND artist:${_quoted(firstArtist(artist))}',
      ],
      release,
    };

    for (final query in queries) {
      final found = await _get(
        'release',
        {'query': query, 'limit': '25'},
        (json) => [
          for (final item in json['releases'] as List) _summary(item as Map),
        ],
      );
      if (found.isNotEmpty) return found;
    }
    return const [];
  }

  Future<Release> fetchRelease(String id) => _get('release/$id', {
    'inc': 'recordings+artist-credits+release-groups',
  }, _release);

  Future<T> _get<T>(
    String path,
    Map<String, String> parameters,
    T Function(Map<String, dynamic> json) parse,
  ) async {
    final uri = Uri.https('musicbrainz.org', '/ws/2/$path', {
      ...parameters,
      'fmt': 'json',
    });
    final response = await _send(uri);

    try {
      return parse(
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>,
      );
    } on Object catch (error) {
      if (error is! FormatException && error is! TypeError) rethrow;
      throw const MusicBrainzException(
        'MusicBrainz envió una respuesta inesperada.',
      );
    }
  }

  Future<http.Response> _send(Uri uri) async {
    for (var attempt = 1; ; attempt++) {
      await _waitForTurn();
      final http.Response response;
      try {
        response = await _client
            .get(uri, headers: const {'User-Agent': _userAgent})
            .timeout(_timeout);
      } on TimeoutException {
        throw const MusicBrainzException(
          'MusicBrainz tardó demasiado en responder.',
        );
      } catch (_) {
        throw const MusicBrainzException(
          'Sin conexión a internet. Revisa la red e inténtalo de nuevo.',
        );
      }

      switch (response.statusCode) {
        case 200:
          return response;
        case 503 when attempt < _attempts:
          final seconds = int.tryParse(response.headers['retry-after'] ?? '');
          // La busqueda descarta peticiones cuando esta saturada y pide muy
          // poca espera; insistir tan pronto suele fallar otra vez.
          await _wait(
            Duration(seconds: max(seconds ?? 0, attempt * 2).clamp(1, 10)),
          );
        case 503:
          throw const MusicBrainzException(
            'MusicBrainz está ocupado. Inténtalo en unos minutos.',
          );
        case 404:
          throw const MusicBrainzException(
            'No se encontró el álbum en MusicBrainz.',
          );
        default:
          throw MusicBrainzException(
            'MusicBrainz respondió con un error (${response.statusCode}).',
          );
      }
    }
  }

  /// Queues callers so that requests start at least [_spacing] apart.
  Future<void> _waitForTurn() => _turn = _turn.then((_) async {
    final last = _lastRequest;
    if (last != null) {
      final pause = _spacing - _clock().difference(last);
      if (pause > Duration.zero) await _wait(pause);
    }
    _lastRequest = _clock();
  });

  // Dentro de comillas Lucene solo interpreta la barra y la propia comilla.
  String _quoted(String text) =>
      '"${text.replaceAll(r'\', r'\\').replaceAll('"', r'\"')}"';

  String _credit(List<dynamic> credits) => [
    for (final credit in credits)
      '${(credit as Map)['name']}${credit['joinphrase'] ?? ''}',
  ].join();

  ReleaseSummary _summary(Map<dynamic, dynamic> json) {
    final group = json['release-group'] as Map?;

    return ReleaseSummary(
      id: json['id'] as String,
      title: json['title'] as String,
      artist: _credit(json['artist-credit'] as List? ?? const []),
      date: json['date'] as String?,
      country: json['country'] as String?,
      status: json['status'] as String?,
      disambiguation: json['disambiguation'] as String?,
      trackCount: json['track-count'] as int? ?? 0,
      score: json['score'] as int? ?? 0,
      isSpecial: (group?['secondary-types'] as List?)?.isNotEmpty ?? false,
    );
  }

  Release _release(Map<String, dynamic> json) {
    final artist = _credit(json['artist-credit'] as List);
    final group = json['release-group'] as Map?;
    final date = (group?['first-release-date'] ?? json['date']) as String?;

    return Release(
      id: json['id'] as String,
      title: json['title'] as String,
      artist: artist,
      year: int.tryParse((date ?? '').split('-').first),
      tracks: [
        for (final medium in json['media'] as List)
          for (final track in (medium as Map)['tracks'] as List? ?? const [])
            ReleaseTrack(
              title: (track as Map)['title'] as String,
              artist: track['artist-credit'] == null
                  ? artist
                  : _credit(track['artist-credit'] as List),
              disc: medium['position'] as int,
              number: track['position'] as int,
              durationMs:
                  (track['length'] ?? (track['recording'] as Map?)?['length'])
                      as int?,
            ),
      ],
    );
  }
}
