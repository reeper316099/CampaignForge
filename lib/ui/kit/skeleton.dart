/// A shimmering placeholder shown while content loads.
library;

import 'package:material_ui/material_ui.dart';

import '../theme/scale.dart';
import '../theme/tokens.dart';

/// A rounded block that sweeps a highlight across itself. The sweep is paint
/// only (nothing is laid out again) and is off under reduced motion, where the
/// block stays still.
class Skeleton extends StatefulWidget {
  /// Creates a placeholder; give it a [width] or put it in a bounded parent.
  const Skeleton({
    this.width,
    this.height = 16,
    this.radius = Radii.sm,
    super.key,
  });

  /// Width; null fills the parent.
  final double? width;

  /// Height.
  final double height;

  /// Corner radius.
  final double radius;

  @override
  State<Skeleton> createState() => _SkeletonState();
}

class _SkeletonState extends State<Skeleton>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1400),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (MediaQuery.disableAnimationsOf(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final t = ForgeTokens.of(context);
    return Semantics(
      label: 'Loading',
      excludeSemantics: true,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) => Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(widget.radius),
            gradient: LinearGradient(
              begin: Alignment(-1.5 + 3 * _c.value, 0),
              end: Alignment(-0.5 + 3 * _c.value, 0),
              colors: [t.surface2, t.surface3, t.surface2],
            ),
          ),
        ),
      ),
    );
  }
}
