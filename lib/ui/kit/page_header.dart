/// The top of a page: title, one line of description, the main action.
library;

import 'package:material_ui/material_ui.dart';

import '../theme/motion.dart';
import '../theme/scale.dart';
import '../theme/tokens.dart';

/// Page title with the ember "forge line" under it.
class PageHeader extends StatelessWidget {
  /// Creates a header.
  const PageHeader({
    required this.title,
    this.description,
    this.primary,
    this.secondary = const [],
    super.key,
  });

  /// Page title (Fraunces display style).
  final String title;

  /// One short line under the title.
  final String? description;

  /// The page's main action, usually a primary [ForgeButton].
  final Widget? primary;

  /// Quieter actions placed before [primary].
  final List<Widget> secondary;

  @override
  Widget build(BuildContext context) {
    final t = ForgeTokens.of(context);
    final text = Theme.of(context).textTheme;
    return Row(
      crossAxisAlignment: CrossAxisAlignment.end,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Semantics(
                header: true,
                child: Text(
                  title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: text.headlineMedium,
                ),
              ),
              const SizedBox(height: Space.md),
              // Decorative: a short gradient bar with a soft glow.
              ExcludeSemantics(
                child: _ForgeLine(
                  child: Container(
                    height: 3,
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(Radii.pill),
                      gradient: LinearGradient(
                        colors: [t.primary, t.secondary],
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: t.primary.withValues(alpha: 0.45),
                          blurRadius: 14,
                        ),
                      ],
                    ),
                  ),
                ),
              ),
              if (description case final description?) ...[
                const SizedBox(height: Space.sm),
                Text(
                  description,
                  style: text.bodyMedium?.copyWith(color: t.textMuted),
                ),
              ],
            ],
          ),
        ),
        const SizedBox(width: Space.lg),
        Wrap(
          spacing: Space.sm,
          runSpacing: Space.sm,
          crossAxisAlignment: WrapCrossAlignment.center,
          children: [...secondary, ?primary],
        ),
      ],
    );
  }
}

/// The bar that "draws" itself to full width the first time it shows.
class _ForgeLine extends StatelessWidget {
  const _ForgeLine({required this.child});

  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (MediaQuery.disableAnimationsOf(context)) {
      return SizedBox(width: 84, child: child);
    }
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 84),
      duration: Motion.slow,
      curve: Motion.out,
      child: child,
      builder: (context, width, child) => SizedBox(width: width, child: child),
    );
  }
}
