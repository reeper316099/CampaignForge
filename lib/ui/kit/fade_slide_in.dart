/// A short arrival animation: fade in while rising a few pixels.
library;

import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';

/// Fades and slides [child] in once, when it is first built. Under reduced
/// motion (the system setting) the child simply appears.
///
/// Use a [ValueKey] to replay it, for example when the screen changes.
class FadeSlideIn extends StatelessWidget {
  /// Creates the animation. [delay] staggers siblings.
  const FadeSlideIn({
    required this.child,
    this.delay = Duration.zero,
    this.distance = 8,
    super.key,
  });

  /// What arrives.
  final Widget child;

  /// Wait before starting.
  final Duration delay;

  /// How far it rises, in pixels.
  final double distance;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) return child;
    final total = Motion.slow + delay;
    final start = delay.inMicroseconds / total.inMicroseconds;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: total,
      curve: Interval(start, 1, curve: Motion.out),
      child: child,
      builder: (context, value, child) => Opacity(
        opacity: value,
        child: Transform.translate(
          offset: Offset(0, (1 - value) * distance),
          child: child,
        ),
      ),
    );
  }
}
