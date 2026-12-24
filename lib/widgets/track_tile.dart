import 'package:flutter/material.dart';

import '../models/audio_track.dart';
import 'cover_image.dart';

class TrackTile extends StatelessWidget {
  final AudioTrack track;
  final bool isCurrent;
  final VoidCallback? onTap;

  const TrackTile({
    super.key,
    required this.track,
    required this.isCurrent,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final subtitle = track.subtitle;

    return ListTile(
      leading: SizedBox.square(dimension: 48, child: _leading(context)),
      title: Text(
        track.title,
        maxLines: 1,
        overflow: TextOverflow.ellipsis,
        style: TextStyle(fontWeight: isCurrent ? FontWeight.bold : null),
      ),
      subtitle: subtitle.isEmpty
          ? null
          : Text(subtitle, maxLines: 1, overflow: TextOverflow.ellipsis),
      onTap: onTap,
    );
  }

  Widget _leading(BuildContext context) {
    final icon = Icon(
      isCurrent ? Icons.graphic_eq : Icons.music_note,
      color: isCurrent ? Colors.indigo : null,
    );
    return CoverImage(
      path: track.coverPath,
      size: 48,
      placeholder: icon,
      overlay: isCurrent
          ? const ColoredBox(
              color: Colors.black45,
              child: Icon(Icons.graphic_eq, color: Colors.white),
            )
          : null,
    );
  }
}
