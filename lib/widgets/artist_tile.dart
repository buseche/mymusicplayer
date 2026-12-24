import 'package:flutter/material.dart';

import '../models/artist_catalog.dart';

class ArtistTile extends StatelessWidget {
  final ArtistEntry artist;
  final VoidCallback onTap;

  const ArtistTile({super.key, required this.artist, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ListTile(
      title: Text(artist.name, maxLines: 1, overflow: TextOverflow.ellipsis),
      subtitle: Text(_counts()),
      onTap: onTap,
    );
  }

  String _counts() {
    final albums = artist.namedAlbumCount;
    final songs = artist.songCount;
    return [
      if (albums > 0) '$albums ${albums == 1 ? 'álbum' : 'álbumes'}',
      '$songs ${songs == 1 ? 'canción' : 'canciones'}',
    ].join(' · ');
  }
}
