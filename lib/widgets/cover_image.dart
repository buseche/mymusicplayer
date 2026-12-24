import 'dart:io';

import 'package:flutter/material.dart';

/// Square cover art, or [placeholder] when there is none or it cannot be read.
class CoverImage extends StatelessWidget {
  final String? path;
  final double size;
  final Widget placeholder;

  /// Drawn over the cover only, never over the placeholder.
  final Widget? overlay;

  const CoverImage({
    super.key,
    required this.path,
    required this.size,
    required this.placeholder,
    this.overlay,
  });

  @override
  Widget build(BuildContext context) {
    final cover = path;
    final top = overlay;
    if (cover == null) return placeholder;

    final image = Image.file(
      File(cover),
      width: size,
      height: size,
      fit: BoxFit.cover,
      // Decoding covers at full size would exhaust memory on long lists.
      cacheWidth: (size * MediaQuery.devicePixelRatioOf(context)).round(),
      errorBuilder: (_, _, _) => placeholder,
    );
    if (top == null) return image;

    return Stack(fit: StackFit.expand, children: [image, top]);
  }
}
