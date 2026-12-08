/// The home screen. It lists campaigns and nothing else.
library;

import 'package:material_ui/material_ui.dart';

import '../common/forge_header.dart';
import '../theme/tokens.dart';

/// The three steps of the loop, shown before any campaign exists.
const List<(IconData, String, String)> _steps = [
  (
    Icons.edit_note,
    '1. Generate a prompt',
    'Campaign Forge writes instructions you paste into any AI.',
  ),
  (
    Icons.fact_check,
    '2. Import and check the reply',
    'Every file is validated and previewed before it gets in.',
  ),
  (
    Icons.menu_book,
    '3. Review and make it yours',
    'Read, edit and link what you accept. You decide what is true.',
  ),
];

/// Dashboard with its empty state.
class DashboardPage extends StatelessWidget {
  /// Creates the dashboard; [onOpenSettings] handles the gear button.
  const DashboardPage({required this.onOpenSettings, super.key});

  /// Opens settings.
  final VoidCallback onOpenSettings;

  @override
  Widget build(BuildContext context) {
    final t = ForgeTokens.of(context);
    final text = Theme.of(context).textTheme;
    return Scaffold(
      body: Column(
        children: [
          ForgeHeader(
            title: 'Campaign Forge',
            actions: [
              IconButton(
                tooltip: 'Settings',
                icon: const Icon(Icons.settings),
                onPressed: onOpenSettings,
              ),
            ],
          ),
          Expanded(
            child: Center(
              child: SingleChildScrollView(
                padding: const EdgeInsets.all(24),
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 560),
                  child: Column(
                    children: [
                      Text('No campaigns yet', style: text.headlineMedium),
                      const SizedBox(height: 24),
                      for (final (icon, title, body) in _steps)
                        Container(
                          margin: const EdgeInsets.only(bottom: 12),
                          padding: const EdgeInsets.all(16),
                          decoration: BoxDecoration(
                            color: t.surface,
                            borderRadius: BorderRadius.circular(t.radius),
                            border: Border.all(color: t.border),
                            boxShadow: t.cardShadow,
                          ),
                          child: Row(
                            children: [
                              Icon(icon, color: t.primary, size: 28),
                              const SizedBox(width: 16),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(title, style: text.titleMedium),
                                    Text(
                                      body,
                                      style: text.bodyMedium?.copyWith(
                                        color: t.textMuted,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
