import 'package:flutter/material.dart';

/// Progress of a long library task; indeterminate while the total is unknown.
class ProgressBanner extends StatelessWidget {
  final String label;
  final int? done;
  final int? total;

  const ProgressBanner({super.key, required this.label, this.done, this.total});

  @override
  Widget build(BuildContext context) {
    final count = total;
    final value = count == null || count == 0 ? null : done! / count;

    return Column(
      children: [
        LinearProgressIndicator(value: value),
        Padding(
          padding: const EdgeInsets.all(8),
          child: Text(value == null ? label : '$label: $done de $count'),
        ),
      ],
    );
  }
}
