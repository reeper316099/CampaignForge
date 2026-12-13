/// The slim bar above the content: breadcrumbs, search, Players view, settings.
library;

import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';

import '../theme/tokens.dart';
import 'campaign_controller.dart';

/// Height of the bar.
const double topBarHeight = 60;

/// Breadcrumbs on the left, actions on the right.
class CampaignTopBar extends StatelessWidget {
  /// Creates the bar.
  const CampaignTopBar({
    required this.campaign,
    required this.onPalette,
    required this.onOpenSettings,
    super.key,
  });

  /// State.
  final CampaignController campaign;

  /// Open the command palette.
  final VoidCallback onPalette;

  /// Open settings.
  final VoidCallback onOpenSettings;

  /// The path to where the user is: campaign, section, open entry.
  List<({String label, VoidCallback? onTap})> _crumbs() {
    final c = campaign;
    String typeLabel(String key) => c.repo.pack.type(key)?.label ?? key;
    final section = c.section;
    final sectionLabel = switch (section) {
      OverviewSection() => 'Overview',
      StudioSection() => 'AI Studio',
      ReviewSection() => 'Review',
      StubsSection() => 'Stubs',
      TrashSection() => 'Trash',
      TypeSection(:final type) => typeLabel(type),
    };
    final crumbs = <({String label, VoidCallback? onTap})>[
      (label: c.repo.info.title, onTap: () => c.go(const OverviewSection())),
    ];
    if (c.draft case final draft?) {
      final type = draft.ref.type;
      crumbs.add((
        label: typeLabel(type),
        onTap: () => c.go(TypeSection(type)),
      ));
      crumbs.add((
        label: '${draft.data['name'] ?? draft.ref.slug}',
        onTap: null,
      ));
    } else if (section is! OverviewSection) {
      crumbs.add((label: sectionLabel, onTap: null));
    }
    return crumbs;
  }

  @override
  Widget build(BuildContext context) {
    final t = ForgeTokens.of(context);
    final text = Theme.of(context).textTheme;
    final c = campaign;
    final crumbs = _crumbs();
    final mac = defaultTargetPlatform == TargetPlatform.macOS;
    return Container(
      height: topBarHeight,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        border: Border(bottom: BorderSide(color: t.border)),
      ),
      child: LayoutBuilder(
        builder: (context, box) {
          final wide = box.maxWidth >= 760;
          return Row(
            children: [
              Expanded(
                child: Row(
                  children: [
                    for (var i = 0; i < crumbs.length; i++) ...[
                      if (i > 0)
                        Padding(
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          child: Icon(
                            Icons.chevron_right,
                            size: 16,
                            color: t.textMuted,
                          ),
                        ),
                      Flexible(
                        child: i == crumbs.length - 1
                            ? Semantics(
                                header: true,
                                child: Text(
                                  crumbs[i].label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: text.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                              )
                            : InkWell(
                                borderRadius: BorderRadius.circular(8),
                                onTap: crumbs[i].onTap,
                                child: Text(
                                  crumbs[i].label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: text.bodyMedium?.copyWith(
                                    color: t.textMuted,
                                  ),
                                ),
                              ),
                      ),
                    ],
                  ],
                ),
              ),
              const SizedBox(width: 12),
              if (wide)
                Tooltip(
                  message: 'Command palette',
                  child: InkWell(
                    borderRadius: BorderRadius.circular(99),
                    onTap: onPalette,
                    child: Container(
                      width: 280,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      decoration: BoxDecoration(
                        color: t.surface,
                        borderRadius: BorderRadius.circular(99),
                        border: Border.all(color: t.border),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.search, size: 18, color: t.textMuted),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'Search…',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: text.bodyMedium?.copyWith(
                                color: t.textMuted,
                              ),
                            ),
                          ),
                          Text(
                            mac ? '⌘K' : 'Ctrl K',
                            style: text.bodySmall?.copyWith(color: t.textMuted),
                          ),
                        ],
                      ),
                    ),
                  ),
                )
              else
                IconButton(
                  tooltip: 'Command palette',
                  icon: const Icon(Icons.search),
                  onPressed: onPalette,
                ),
              const SizedBox(width: 8),
              FilterChip(
                avatar: Icon(
                  c.playersView
                      ? Icons.visibility
                      : Icons.visibility_off_outlined,
                  size: 18,
                ),
                label: const Text('Players view'),
                selected: c.playersView,
                onSelected: (_) => c.togglePlayersView(),
              ),
              IconButton(
                tooltip: 'Settings',
                icon: const Icon(Icons.settings),
                onPressed: onOpenSettings,
              ),
            ],
          );
        },
      ),
    );
  }
}
