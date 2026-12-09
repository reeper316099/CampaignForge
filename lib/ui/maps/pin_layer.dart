/// Pins drawn over the picture. They are positioned from fractions of the
/// picture and drawn at a fixed screen size, so zooming never changes how big
/// or where they are.
library;

import 'package:material_ui/material_ui.dart';

import '../../domain/maps/pins.dart';
import '../theme/tokens.dart';

/// One pin marker with its label.
class PinMarker extends StatelessWidget {
  /// Creates a marker.
  const PinMarker({
    required this.pin,
    required this.selected,
    this.onTap,
    this.onPanUpdate,
    this.onPanEnd,
    super.key,
  });

  /// What to draw.
  final MapPin pin;

  /// Highlighted while being edited or dragged.
  final bool selected;

  /// Tapped.
  final VoidCallback? onTap;

  /// Dragged by this many screen pixels.
  final void Function(Offset delta)? onPanUpdate;

  /// Drag finished.
  final VoidCallback? onPanEnd;

  @override
  Widget build(BuildContext context) {
    final t = ForgeTokens.of(context);
    final players = pin.visibility == pinPlayers;
    return Semantics(
      button: true,
      label:
          '${pin.label}, ${players ? 'visible to players' : 'DM only'}'
          '${pin.ref == null ? '' : ', linked to ${pin.ref}'}',
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: onTap,
        onPanUpdate: onPanUpdate == null ? null : (d) => onPanUpdate!(d.delta),
        onPanEnd: onPanEnd == null ? null : (_) => onPanEnd!(),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              constraints: const BoxConstraints(maxWidth: 160),
              decoration: BoxDecoration(
                color: t.surface,
                border: Border.all(
                  color: selected ? t.primary : t.border,
                  width: selected ? 2 : 1,
                ),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    players ? Icons.visibility : Icons.visibility_off,
                    size: 12,
                  ),
                  const SizedBox(width: 4),
                  Flexible(
                    child: Text(
                      pin.label,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: Theme.of(context).textTheme.labelSmall,
                    ),
                  ),
                ],
              ),
            ),
            Icon(Icons.place, size: 28, color: selected ? t.primary : t.accent),
          ],
        ),
      ),
    );
  }
}

/// Places [children] (pins, with their picture fractions) over a picture of
/// [width] x [height] scene pixels, undoing the zoom on each marker.
class PinLayer extends StatelessWidget {
  /// Creates the layer.
  const PinLayer({
    required this.width,
    required this.height,
    required this.scale,
    required this.pins,
    super.key,
  });

  /// Picture width in pixels.
  final double width;

  /// Picture height in pixels.
  final double height;

  /// Current zoom.
  final double scale;

  /// Each pin with the marker to draw for it.
  final List<(MapPin, Widget)> pins;

  @override
  Widget build(BuildContext context) => Stack(
    clipBehavior: Clip.none,
    children: [
      for (final (pin, marker) in pins)
        if (pin.placed)
          Positioned(
            left: pin.x! * width,
            top: pin.y! * height,
            // The tip of the marker (bottom centre) sits on the point, and
            // stays there while the marker is scaled back to a fixed size.
            child: FractionalTranslation(
              translation: const Offset(-0.5, -1),
              child: Transform.scale(
                scale: 1 / scale,
                alignment: Alignment.bottomCenter,
                child: marker,
              ),
            ),
          ),
    ],
  );
}
