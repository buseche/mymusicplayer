typedef ProgressCallback = void Function(int done, int total);

class LibraryDirectories {
  final String documents;
  final String cache;

  const LibraryDirectories({required this.documents, required this.cache});
}
