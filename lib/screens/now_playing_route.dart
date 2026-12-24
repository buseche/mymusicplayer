import 'package:flutter/material.dart';

import '../services/audio_player_service.dart';
import 'now_playing_screen.dart';

/// Slides the player over the current screen, which stays alive and visible
/// while the view is dragged away.
class NowPlayingRoute extends PageRoute<void> {
  NowPlayingRoute(this.audioService);

  final AudioPlayerService audioService;

  // Con el dedo encima la curva desfasaria la vista respecto al gesto.
  bool _linear = false;

  @override
  bool get opaque => false;

  @override
  bool get maintainState => true;

  @override
  Color? get barrierColor => null;

  @override
  String? get barrierLabel => null;

  @override
  Duration get transitionDuration => const Duration(milliseconds: 300);

  @override
  Widget buildPage(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
  ) => NowPlayingScreen(
    audioService: audioService,
    onDragStart: () => _linear = true,
    onDragUpdate: _dragBy,
    onDragEnd: _endDrag,
  );

  @override
  Widget buildTransitions(
    BuildContext context,
    Animation<double> animation,
    Animation<double> secondaryAnimation,
    Widget child,
  ) => AnimatedBuilder(
    animation: animation,
    child: child,
    builder: (context, child) {
      final shown = _linear
          ? animation.value
          : Curves.easeOutCubic.transform(animation.value);
      return FractionalTranslation(
        translation: Offset(0, 1 - shown),
        child: child,
      );
    },
  );

  /// Moves the view by [fraction] of its height, downwards when positive.
  void _dragBy(double fraction) {
    if (!isCurrent) return;
    // En cero exacto el pop posterior no notificaria y la ruta quedaria viva.
    controller!.value = (controller!.value - fraction).clamp(0.001, 1.0);
  }

  void _endDrag({required bool close}) {
    if (!isCurrent) return;
    if (close) {
      navigator!.pop();
    } else {
      controller!.forward().whenComplete(() => _linear = false);
    }
  }
}
