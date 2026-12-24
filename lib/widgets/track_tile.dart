import 'dart:io';

import 'package:flutter/material.dart';

import '../models/audio_track.dart';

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
    final cover = track.coverPath;
    if (cover == null) return icon;

    final image = Image.file(
      File(cover),
      fit: BoxFit.cover,
      // Decoding covers at full size would exhaust memory on long lists.
      cacheWidth: (48 * MediaQuery.devicePixelRatioOf(context)).round(),
      errorBuilder: (_, _, _) => icon,
    );
    if (!isCurrent) return image;

    return Stack(
      fit: StackFit.expand,
      children: [
        image,
        const ColoredBox(
          color: Colors.black45,
          child: Icon(Icons.graphic_eq, color: Colors.white),
        ),
      ],
    );
  }
}
