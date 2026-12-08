/// The gradient bar at the top of a page.
library;

import 'package:material_ui/material_ui.dart';

import '../theme/palette.dart';
import '../theme/tokens.dart';

/// A title with actions over a soft arcane-to-ember gradient.
class ForgeHeader extends StatelessWidget {
  /// Creates a header.
  const ForgeHeader({required this.title, this.actions = const [], super.key});

  /// Heading text.
  final String title;

  /// Buttons on the right.
  final List<Widget> actions;

  @override
  Widget build(BuildContext context) {
    final t = ForgeTokens.of(context);
    Color tint(Color c) =>
        Color.alphaBlend(c.withValues(alpha: headerTintOpacity), t.surface);
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(colors: [tint(t.secondary), tint(t.primary)]),
        border: Border(bottom: BorderSide(color: t.border)),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 24, vertical: 16),
        child: Row(
          children: [
            Expanded(
              child: Semantics(
                header: true,
                child: Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: Theme.of(context).textTheme.headlineSmall
                      ?.copyWith(fontWeight: FontWeight.w600),
                ),
              ),
            ),
            ...actions,
          ],
        ),
      ),
    );
  }
}
