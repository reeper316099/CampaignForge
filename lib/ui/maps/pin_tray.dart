/// The side column: pins waiting to be placed, then every pin as a text table
/// (the fallback for people who can't or don't want to use the picture).
library;

import 'package:material_ui/material_ui.dart';

import '../../domain/maps/pins.dart';
import '../theme/tokens.dart';

/// Lists pins; the unplaced ones can be dragged onto the picture or placed at
/// its centre with a button.
class PinTray extends StatelessWidget {
  /// Creates the tray.
  const PinTray({
    required this.pins,
    required this.nameOf,
    required this.editing,
    required this.onSelect,
    required this.onPlaceCentre,
    super.key,
  });

  /// All pins, in file order.
  final List<MapPin> pins;

  /// Display name for a `type/slug`, or null if there is none.
  final String? Function(String ref) nameOf;

  /// Whether pins can be changed.
  final bool editing;

  /// A row was tapped.
  final void Function(int index) onSelect;

  /// "Place at centre" for an unplaced pin.
  final void Function(int index) onPlaceCentre;

  @override
  Widget build(BuildContext context) {
    final text = Theme.of(context).textTheme;
    final t = ForgeTokens.of(context);
    final waiting = [
      for (final (i, p) in pins.indexed)
        if (!p.placed) i,
    ];
    return ListView(
      padding: const EdgeInsets.all(12),
      children: [
        if (waiting.isNotEmpty) ...[
          Semantics(
            header: true,
            child: Text(
              'Not placed yet (${waiting.length})',
              style: text.titleSmall,
            ),
          ),
          Text(
            editing
                ? 'Drag one onto the picture, or use Place.'
                : 'Switch on Edit pins to place these.',
            style: text.bodySmall?.copyWith(color: t.textMuted),
          ),
          for (final i in waiting)
            _Waiting(
              key: ValueKey('tray-$i'),
              index: i,
              pin: pins[i],
              editing: editing,
              onPlaceCentre: () => onPlaceCentre(i),
              onSelect: () => onSelect(i),
            ),
          const Divider(),
        ],
        Semantics(
          header: true,
          child: Text('All pins (${pins.length})', style: text.titleSmall),
        ),
        if (pins.isEmpty)
          Text(
            editing
                ? 'Click the picture to add a pin.'
                : 'No pins on this map.',
            style: text.bodySmall?.copyWith(color: t.textMuted),
          ),
        for (final (i, p) in pins.indexed)
          ListTile(
            key: ValueKey('pin-row-$i'),
            dense: true,
            contentPadding: EdgeInsets.zero,
            leading: Icon(
              p.visibility == pinPlayers
                  ? Icons.visibility
                  : Icons.visibility_off,
              size: 18,
              semanticLabel: p.visibility == pinPlayers
                  ? 'Visible to players'
                  : 'DM only',
            ),
            title: Text(p.label),
            subtitle: Text(
              [
                if (p.ref case final ref?) nameOf(ref) ?? '$ref (missing)',
                if (!p.placed) 'not placed',
                if (p.note.isNotEmpty) p.note,
              ].join(' · '),
            ),
            onTap: () => onSelect(i),
          ),
      ],
    );
  }
}

class _Waiting extends StatelessWidget {
  const _Waiting({
    required this.index,
    required this.pin,
    required this.editing,
    required this.onPlaceCentre,
    required this.onSelect,
    super.key,
  });

  final int index;
  final MapPin pin;
  final bool editing;
  final VoidCallback onPlaceCentre;
  final VoidCallback onSelect;

  @override
  Widget build(BuildContext context) {
    final chip = Chip(
      avatar: const Icon(Icons.place, size: 16),
      label: Text(pin.label, overflow: TextOverflow.ellipsis),
    );
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Expanded(
            child: editing
                ? Draggable<int>(
                    data: index,
                    // The dragged chip's corner sits on the pointer, so the drop
                    // point is exactly where the pointer is released.
                    dragAnchorStrategy: pointerDragAnchorStrategy,
                    feedback: Material(
                      color: Colors.transparent,
                      child: SizedBox(width: 120, height: 32, child: chip),
                    ),
                    childWhenDragging: Opacity(opacity: 0.4, child: chip),
                    child: GestureDetector(onTap: onSelect, child: chip),
                  )
                : chip,
          ),
          if (editing)
            TextButton(onPressed: onPlaceCentre, child: const Text('Place')),
        ],
      ),
    );
  }
}
