/// Map pins and the coordinate math behind them. Pins are stored as fractions
/// of the picture (0.0 to 1.0 across and down) so they stay right at any zoom,
/// window size or picture resolution. Everything here is plain numbers.
library;

import 'dart:math' as math;

/// Who may see a pin.
const String pinDm = 'dm';

/// Pin visible to players.
const String pinPlayers = 'players';

/// One pin. `x` and `y` are null while it waits in the tray.
class MapPin {
  /// Creates a pin.
  const MapPin({
    required this.label,
    this.ref,
    this.x,
    this.y,
    this.visibility = pinDm,
    this.note = '',
  });

  /// Reads a pin from front matter; null if it has no usable label.
  static MapPin? fromData(Object? raw) {
    if (raw is! Map<Object?, Object?>) return null;
    final label = raw['label'];
    if (label is! String || label.trim().isEmpty) return null;
    double? coordinate(Object? v) =>
        v is num && v.isFinite ? v.toDouble().clamp(0.0, 1.0) : null;
    var x = coordinate(raw['x']);
    var y = coordinate(raw['y']);
    // A pin with only one coordinate is not placed.
    if (x == null || y == null) {
      x = null;
      y = null;
    }
    return MapPin(
      label: label,
      ref: raw['ref'] is String ? raw['ref']! as String : null,
      x: x,
      y: y,
      visibility: raw['visibility'] == pinPlayers ? pinPlayers : pinDm,
      note: raw['note'] is String ? raw['note']! as String : '',
    );
  }

  /// Text shown on the pin.
  final String label;

  /// `type/slug` of a linked entry, if any.
  final String? ref;

  /// Fraction across the picture, or null if not placed.
  final double? x;

  /// Fraction down the picture, or null if not placed.
  final double? y;

  /// `dm` or `players`.
  final String visibility;

  /// Short note.
  final String note;

  /// True once it has a place on the map.
  bool get placed => x != null && y != null;

  /// A copy with changes. Pass `unplace` to send it back to the tray.
  MapPin copyWith({
    String? label,
    String? ref,
    bool clearRef = false,
    double? x,
    double? y,
    bool unplace = false,
    String? visibility,
    String? note,
  }) => MapPin(
    label: label ?? this.label,
    ref: clearRef ? null : (ref ?? this.ref),
    x: unplace ? null : (x ?? this.x),
    y: unplace ? null : (y ?? this.y),
    visibility: visibility ?? this.visibility,
    note: note ?? this.note,
  );

  /// Front matter form; empty values are left out.
  Map<String, Object?> toData() => {
    'label': label,
    'ref': ?ref,
    if (placed) 'x': _round(x!),
    if (placed) 'y': _round(y!),
    'visibility': visibility,
    if (note.isNotEmpty) 'note': note,
  };
}

double _round(double v) => (v * 10000).round() / 10000;

/// Reads the `pins` list, skipping entries that are not pins.
List<MapPin> parsePins(Object? raw) => [
  if (raw is List<Object?>)
    for (final item in raw) ?MapPin.fromData(item),
];

/// Writes pins back; the order is kept.
List<Map<String, Object?>> pinsToData(List<MapPin> pins) => [
  for (final pin in pins) pin.toData(),
];

/// A point in some coordinate space.
typedef Pt = ({double x, double y});

/// How the picture is placed in the viewer: the scene (picture pixels) is
/// multiplied by [scale] and moved by ([dx], [dy]) to reach the screen.
class MapTransform {
  /// Creates a transform.
  const MapTransform({this.scale = 1, this.dx = 0, this.dy = 0});

  /// Zoom factor.
  final double scale;

  /// Screen position of the picture's left edge.
  final double dx;

  /// Screen position of the picture's top edge.
  final double dy;

  /// Screen point to a point in picture pixels.
  Pt toScene(Pt screen) =>
      (x: (screen.x - dx) / scale, y: (screen.y - dy) / scale);

  /// A point in picture pixels to the screen.
  Pt toScreen(Pt scene) => (x: scene.x * scale + dx, y: scene.y * scale + dy);

  /// A pin position to the screen, for a picture of this size.
  Pt pinToScreen(double x, double y, double width, double height) =>
      toScreen((x: x * width, y: y * height));

  /// A screen point to a pin position, clamped to the picture. Null for a
  /// picture with no size.
  Pt? screenToPin(Pt screen, double width, double height) {
    if (width <= 0 || height <= 0) return null;
    final scene = toScene(screen);
    return (
      x: (scene.x / width).clamp(0.0, 1.0),
      y: (scene.y / height).clamp(0.0, 1.0),
    );
  }
}

/// The transform that shows the whole picture centered in a view.
MapTransform fitTransform(
  double viewWidth,
  double viewHeight,
  double width,
  double height,
) {
  if (width <= 0 || height <= 0 || viewWidth <= 0 || viewHeight <= 0) {
    return const MapTransform();
  }
  final scale = math.min(viewWidth / width, viewHeight / height);
  return MapTransform(
    scale: scale,
    dx: (viewWidth - width * scale) / 2,
    dy: (viewHeight - height * scale) / 2,
  );
}

/// Zooms by [factor] keeping the picture point under [center] where it is.
MapTransform zoomAbout(
  MapTransform t,
  Pt center,
  double factor, {
  double min = 0.05,
  double max = 16,
}) {
  final next = (t.scale * factor).clamp(min, max);
  final ratio = next / t.scale;
  return MapTransform(
    scale: next,
    dx: center.x - (center.x - t.dx) * ratio,
    dy: center.y - (center.y - t.dy) * ratio,
  );
}

/// New position after dragging a pin by a screen distance, at the given zoom.
/// Dividing by the zoom is what keeps the pin under the pointer.
Pt dragPin(
  Pt from,
  double screenDx,
  double screenDy,
  double scale,
  double width,
  double height,
) => (
  x: (from.x + screenDx / scale / width).clamp(0.0, 1.0),
  y: (from.y + screenDy / scale / height).clamp(0.0, 1.0),
);

/// Pins players may see: only those marked `players`.
List<MapPin> playerPins(List<MapPin> pins) => [
  for (final pin in pins)
    if (pin.visibility == pinPlayers) pin,
];
