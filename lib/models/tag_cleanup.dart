import 'sort_key.dart';

final _topicSuffix = RegExp(r'\s+-\s+topic$', caseSensitive: false);

/// Text of a tag without the junk some files carry; null when nothing is left.
String? cleanTag(String? value) {
  final text = value?.replaceAll(RegExp('[\u0000\uFEFF]'), '').trim();
  if (text == null || text.isEmpty || text.toLowerCase() == '<unknown>') {
    return null;
  }
  return text;
}

/// YouTube names its generated artist channels "Name - Topic".
String? cleanArtist(String? value) =>
    cleanTag(cleanTag(value)?.replaceFirst(_topicSuffix, ''));

// Solo ruido de edicion: "(Live)" o "(Blue Album)" distinguen grabaciones.
const _noise =
    r'(?:remaster(?:ed|izado)?|deluxe|edition|edici[oó]n|anniversary|'
    r'aniversario|expanded|bonus track|feat\.?|ft\.|'
    r'official (?:music )?(?:video|audio)|lyrics?)';
final _noiseBrackets = RegExp(
  '\\s*[\\(\\[][^\\)\\]]*\\b$_noise[^\\)\\]]*[\\)\\]]',
  caseSensitive: false,
);
final _noiseSuffix = RegExp(
  r'\s+-\s+(?:\d{4}\s+)?(?:digital(?:ly)?\s+)?remaster(?:ed|izado)?\b.*$',
  caseSensitive: false,
);

String _withoutNoise(String text) {
  final bare = (cleanTag(text) ?? '')
      .replaceAll(_noiseBrackets, '')
      .replaceFirst(_noiseSuffix, '')
      .trim();
  return bare.isEmpty ? text.trim() : bare;
}

String searchAlbum(String album) => _withoutNoise(album);

String searchTitle(String title) => _withoutNoise(title);

/// Key to compare titles and names written by different people.
String matchKey(String text) => sortKey(searchTitle(text))
    .replaceAll('&', ' and ')
    .replaceAll(RegExp('[\'’‘`´]'), '')
    .replaceAll(RegExp(r'[^\p{L}\p{N}~]+', unicode: true), ' ')
    .trim();

final _collaborators = RegExp(
  r'\s*(?:/|;|,|\sfeat\.?\s|\sft\.\s)\s*',
  caseSensitive: false,
);

String firstArtist(String artist) => artist.split(_collaborators).first.trim();

/// Whether two credits name a common artist.
bool sameArtist(String a, String b) {
  Set<String> names(String credit) => {
    for (final name in [credit, ...credit.split(_collaborators)])
      matchKey(name).replaceFirst(RegExp('^the '), ''),
  }..remove('');
  return names(a).intersection(names(b)).isNotEmpty;
}
