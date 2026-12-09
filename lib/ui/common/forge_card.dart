/// The card used on the dashboard and in grids: it lifts on hover or focus.
library;

import 'package:material_ui/material_ui.dart';

import '../theme/theme.dart';
import '../theme/tokens.dart';

/// A clickable, keyboard-focusable card.
class ForgeCard extends StatefulWidget {
  /// Creates a card.
  const ForgeCard({
    required this.child,
    required this.onTap,
    required this.label,
    this.selected = false,
    super.key,
  });

  /// Content.
  final Widget child;

  /// Click or Enter.
  final VoidCallback onTap;

  /// Read by screen readers.
  final String label;

  /// Draws a stronger outline.
  final bool selected;

  @override
  State<ForgeCard> createState() => _ForgeCardState();
}

class _ForgeCardState extends State<ForgeCard> {
  bool _hover = false;
  bool _focus = false;

  @override
  Widget build(BuildContext context) {
    final t = ForgeTokens.of(context);
    final still = MediaQuery.disableAnimationsOf(context);
    final lifted = _hover || _focus;
    final radius = BorderRadius.circular(t.radius);
    return Semantics(
      button: true,
      selected: widget.selected,
      label: widget.label,
      child: AnimatedContainer(
        duration: still ? Duration.zero : forgeMotion,
        transform: Matrix4.translationValues(0, lifted && !still ? -2 : 0, 0),
        decoration: BoxDecoration(
          color: t.surface,
          borderRadius: radius,
          // A thicker outline marks focus and selection without relying on hue.
          border: Border.all(
            color: _focus || widget.selected ? t.accent : t.border,
            width: _focus || widget.selected ? 2 : 1,
          ),
          boxShadow: lifted ? t.cardShadow : const [],
        ),
        child: Material(
          type: MaterialType.transparency,
          child: InkWell(
            borderRadius: radius,
            onTap: widget.onTap,
            onHover: (value) => setState(() => _hover = value),
            onFocusChange: (value) => setState(() => _focus = value),
            child: widget.child,
          ),
        ),
      ),
    );
  }
}
