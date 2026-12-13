/// The one button used across the app: four kinds, every state.
library;

import 'package:material_ui/material_ui.dart';

import '../theme/scale.dart';
import '../theme/tokens.dart';

/// How loud a button is.
enum ForgeButtonKind {
  /// The one main action on a screen (ember fill, soft glow).
  primary,

  /// An ordinary action (outlined).
  secondary,

  /// A quiet action (text only).
  ghost,

  /// Something destructive (danger fill).
  danger,
}

/// A button with an optional icon and a loading state.
///
/// States: default, hover, pressed and keyboard focus (accent ring, from the
/// theme), disabled (`onPressed` null) and loading (shows a spinner, ignores
/// taps, keeps its width so nothing jumps).
class ForgeButton extends StatelessWidget {
  /// Creates a button.
  const ForgeButton({
    required this.label,
    required this.onPressed,
    this.kind = ForgeButtonKind.secondary,
    this.icon,
    this.loading = false,
    super.key,
  });

  /// Text.
  final String label;

  /// Action; null disables the button.
  final VoidCallback? onPressed;

  /// Look.
  final ForgeButtonKind kind;

  /// Optional leading icon.
  final IconData? icon;

  /// Shows a spinner and ignores taps.
  final bool loading;

  @override
  Widget build(BuildContext context) {
    final t = ForgeTokens.of(context);
    final callback = loading ? null : onPressed;
    final Widget lead = loading
        ? const SizedBox(
            width: 16,
            height: 16,
            child: CircularProgressIndicator(strokeWidth: 2),
          )
        : Icon(icon, size: 18);
    final hasLead = loading || icon != null;
    final content = Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (hasLead) ...[lead, const SizedBox(width: Space.sm)],
        Flexible(
          child: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
        ),
      ],
    );
    final glow = ButtonStyle(
      elevation: WidgetStateProperty.resolveWith(
        (s) =>
            s.contains(WidgetState.disabled) || s.contains(WidgetState.pressed)
            ? 0
            : s.contains(WidgetState.hovered)
            ? 6
            : 3,
      ),
      shadowColor: WidgetStatePropertyAll(t.primary.withValues(alpha: 0.35)),
    );
    final Widget button = switch (kind) {
      ForgeButtonKind.primary => FilledButton(
        onPressed: callback,
        style: glow.copyWith(
          backgroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.disabled) ? t.surface3 : t.primary,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.disabled) ? t.textMuted : t.onFill,
          ),
        ),
        child: content,
      ),
      ForgeButtonKind.danger => FilledButton(
        onPressed: callback,
        style: ButtonStyle(
          backgroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.disabled) ? t.surface3 : t.danger,
          ),
          foregroundColor: WidgetStateProperty.resolveWith(
            (s) => s.contains(WidgetState.disabled) ? t.textMuted : t.onFill,
          ),
        ),
        child: content,
      ),
      ForgeButtonKind.secondary => OutlinedButton(
        onPressed: callback,
        child: content,
      ),
      ForgeButtonKind.ghost => TextButton(onPressed: callback, child: content),
    };
    return Semantics(
      button: true,
      enabled: callback != null,
      label: loading ? '$label, loading' : label,
      excludeSemantics: true,
      child: button,
    );
  }
}

/// An icon-only button. The tooltip is required: it is also the screen-reader
/// label.
class ForgeIconButton extends StatelessWidget {
  /// Creates an icon button.
  const ForgeIconButton({
    required this.icon,
    required this.tooltip,
    required this.onPressed,
    this.selected = false,
    super.key,
  });

  /// Symbol.
  final IconData icon;

  /// Name of the action (tooltip and screen-reader label).
  final String tooltip;

  /// Action; null disables it.
  final VoidCallback? onPressed;

  /// Shows a filled background for a toggled-on state.
  final bool selected;

  @override
  Widget build(BuildContext context) {
    final t = ForgeTokens.of(context);
    return IconButton(
      tooltip: tooltip,
      icon: Icon(icon),
      isSelected: selected,
      selectedIcon: Icon(icon, color: t.primary),
      style: IconButton.styleFrom(
        backgroundColor: selected ? t.surface2 : null,
        minimumSize: const Size.square(40),
      ),
      onPressed: onPressed,
    );
  }
}
