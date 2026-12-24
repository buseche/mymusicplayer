import 'package:flutter/material.dart';

import '../models/release.dart';

String describeRelease(ReleaseSummary release) => [
  release.date,
  release.country,
  '${release.trackCount} pistas',
  release.disambiguation,
].where((part) => part != null && part.isNotEmpty).join(' · ');

/// Lets the user pick another edition when the proposed one is wrong.
Future<ReleaseSummary?> showReleasePicker(
  BuildContext context,
  List<ReleaseSummary> releases,
  String? currentId,
) => showModalBottomSheet<ReleaseSummary>(
  context: context,
  builder: (context) => SafeArea(
    child: ListView.builder(
      itemCount: releases.length,
      itemBuilder: (context, index) {
        final release = releases[index];
        return ListTile(
          selected: release.id == currentId,
          title: Text('${release.title} · ${release.artist}'),
          subtitle: Text(describeRelease(release)),
          onTap: () => Navigator.pop(context, release),
        );
      },
    ),
  ),
);
