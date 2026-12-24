const _accented = {
  'a': 'áàäâãåā',
  'c': 'çćč',
  'e': 'éèëêēėę',
  'i': 'íìïîīį',
  'o': 'óòöôõøō',
  'u': 'úùüûūů',
  'y': 'ýÿ',
};

final _plain = {
  for (final entry in _accented.entries)
    for (final letter in entry.value.split('')) letter: entry.key,
  // La ñ es letra propia: '~' la coloca despues de cualquier "n" + letra.
  'ñ': 'n~',
};

final _combiningMarks = RegExp('[\u0300-\u036f]');
final _spaces = RegExp(r'\s+');

/// Key to compare and group names ignoring case, accents and extra spaces.
String sortKey(String text) => text
    .toLowerCase()
    // Algunas etiquetas guardan la tilde como caracter combinante.
    .replaceAll('n\u0303', 'ñ')
    .replaceAll(_combiningMarks, '')
    .split('')
    .map((letter) => _plain[letter] ?? letter)
    .join()
    .trim()
    .replaceAll(_spaces, ' ');
