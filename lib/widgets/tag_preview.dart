import 'package:flutter/material.dart';

import '../models/tag_matcher.dart';

/// Old and new values of one track.
class TagPreview extends StatelessWidget {
  final TrackProposal proposal;
  final bool selected;
  final ValueChanged<bool>? onChanged;

  const TagPreview({
    super.key,
    required this.proposal,
    required this.selected,
    required this.onChanged,
  });

  @override
  Widget build(BuildContext context) {
    final track = proposal.track;
    final tags = proposal.proposed;
    if (tags == null || !proposal.changes) {
      return ListTile(
        enabled: false,
        title: Text(track.title),
        subtitle: Text(
          tags == null ? 'Sin coincidencia: no se modifica' : 'Sin cambios',
        ),
      );
    }

    String? change(String label, Object? from, Object? to) =>
        to == null || from == to ? null : '$label: ${from ?? '-'} → $to';

    final lines = [
      if (proposal.confidence == MatchConfidence.uncertain)
        'Coincidencia dudosa: revísala antes de marcarla',
      ?change('Artista', track.artist, tags.artist),
      ?change('Álbum', track.album, tags.album),
      ?change('Año', track.year, tags.year),
      ?change('Disco', track.discNumber, tags.discNumber),
      ?change('Pista', track.trackNumber, tags.trackNumber),
    ];

    return CheckboxListTile(
      value: selected,
      onChanged: onChanged == null
          ? null
          : (value) => onChanged!(value ?? false),
      title: Text(
        track.title == tags.title
            ? tags.title
            : '${track.title} → ${tags.title}',
      ),
      subtitle: lines.isEmpty ? null : Text(lines.join('\n')),
    );
  }
}
