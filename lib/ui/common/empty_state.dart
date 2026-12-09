/// What a screen shows when there is nothing to list.
library;

import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';

/// An icon, a heading, an explanation and an optional next step.
class EmptyState extends StatelessWidget {
  /// Creates it.
  const EmptyState({
    required this.icon,
    required this.title,
    this.message,
    this.action,
    super.key,
  });

  /// Illustration.
  final IconData icon;

  /// Short heading.
  final String title;

  /// Explanation.
  final String? message;

  /// Button for what to do next.
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = ForgeTokens.of(context);
    final text = Theme.of(context).textTheme;
    return Center(
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            Icon(icon, size: 48, color: t.textMuted),
            const SizedBox(height: 12),
            Text(title, style: text.titleLarge, textAlign: TextAlign.center),
            if (message case final message?) ...[
              const SizedBox(height: 8),
              Text(
                message,
                textAlign: TextAlign.center,
                style: text.bodyMedium?.copyWith(color: t.textMuted),
              ),
            ],
            if (action case final action?) ...[
              const SizedBox(height: 16),
              action,
            ],
          ],
        ),
      ),
    );
  }
}
