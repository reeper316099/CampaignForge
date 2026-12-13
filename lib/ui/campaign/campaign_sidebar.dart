/// The left navigation of an open campaign: switcher, then three groups.
library;

import 'package:material_ui/material_ui.dart';

import '../entity/type_icons.dart';
import '../theme/tokens.dart';
import 'campaign_controller.dart';

/// Width of the sidebar.
const double sidebarWidth = 256;

/// Brand, campaign switcher, Workspace, Library and Housekeeping.
class CampaignSidebar extends StatelessWidget {
  /// Creates the sidebar.
  const CampaignSidebar({
    required this.campaign,
    required this.onBack,
    super.key,
  });

  /// State.
  final CampaignController campaign;

  /// Return to the list of campaigns.
  final VoidCallback onBack;

  @override
  Widget build(BuildContext context) {
    final c = campaign;
    final t = ForgeTokens.of(context);
    final counts = c.counts;
    final text = Theme.of(context).textTheme;

    Widget group(String label) => Padding(
      padding: const EdgeInsets.fromLTRB(20, 16, 20, 4),
      child: Semantics(
        header: true,
        child: Text(
          label.toUpperCase(),
          style: text.labelSmall?.copyWith(
            color: t.textMuted,
            letterSpacing: 1.1,
            fontWeight: FontWeight.w600,
          ),
        ),
      ),
    );

    Widget item(
      IconData icon,
      String label,
      Section section, {
      int? count,
      bool badge = false,
    }) {
      final on = switch (c.draft) {
        // While an entry is open, its type is where you are.
        final draft? => section == TypeSection(draft.ref.type),
        null => c.section == section,
      };
      return Padding(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 1),
        child: ListTile(
          dense: true,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
          contentPadding: const EdgeInsets.symmetric(horizontal: 10),
          horizontalTitleGap: 10,
          selected: on,
          selectedTileColor: t.surface2,
          selectedColor: t.text,
          leading: Icon(icon, size: 20, color: on ? t.primary : t.textMuted),
          title: Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: on ? const TextStyle(fontWeight: FontWeight.w600) : null,
          ),
          trailing: count == null || count == 0
              ? null
              : badge
              ? _CountPill(count: count)
              : Text(
                  '$count',
                  style: text.bodySmall?.copyWith(
                    color: t.textMuted,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
          onTap: () => c.go(section),
        ),
      );
    }

    return Container(
      width: sidebarWidth,
      decoration: BoxDecoration(
        color: t.surface,
        border: Border(right: BorderSide(color: t.border)),
      ),
      child: Material(
        type: MaterialType.transparency,
        // One list, so everything stays reachable at 200% text and in the
        // smallest window.
        child: ListView(
          children: [
            _Brand(tokens: t),
            _CampaignSwitcher(
              title: c.repo.info.title,
              system: c.repo.pack.name,
              onTap: onBack,
            ),
            group('Workspace'),
            item(Icons.home_outlined, 'Overview', const OverviewSection()),
            if (!c.playersView) ...[
              item(Icons.auto_awesome, 'AI Studio', const StudioSection()),
              item(
                Icons.rate_review_outlined,
                'Review',
                const ReviewSection(),
                count: c.reviewCount,
                badge: true,
              ),
            ],
            group('Library'),
            for (final type in c.repo.pack.types)
              item(
                typeIcon(type.icon),
                type.label,
                TypeSection(type.key),
                count: counts[type.key],
              ),
            if (!c.playersView) ...[
              group('Housekeeping'),
              item(
                Icons.crop_square,
                'Stubs',
                const StubsSection(),
                count: c.stubCount,
              ),
              item(Icons.delete_outline, 'Trash', const TrashSection()),
              const SizedBox(height: 16),
            ],
          ],
        ),
      ),
    );
  }
}

/// The app name over a small gradient mark.
class _Brand extends StatelessWidget {
  const _Brand({required this.tokens});

  final ForgeTokens tokens;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsets.fromLTRB(20, 18, 20, 10),
    child: Row(
      children: [
        DecoratedBox(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(9),
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [tokens.secondary, tokens.primary],
            ),
          ),
          child: SizedBox(
            width: 30,
            height: 30,
            child: Icon(Icons.hardware, size: 18, color: tokens.onFill),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Text(
            'Campaign Forge',
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.titleMedium
                ?.copyWith(fontWeight: FontWeight.w700),
          ),
        ),
      ],
    ),
  );
}

/// The open campaign; tapping it returns to the list of campaigns.
class _CampaignSwitcher extends StatelessWidget {
  const _CampaignSwitcher({
    required this.title,
    required this.system,
    required this.onTap,
  });

  final String title;
  final String system;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final t = ForgeTokens.of(context);
    final text = Theme.of(context).textTheme;
    return Padding(
      padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
      child: Tooltip(
        message: 'All campaigns',
        child: Semantics(
          button: true,
          label: 'All campaigns. Open campaign: $title',
          excludeSemantics: true,
          child: InkWell(
            borderRadius: BorderRadius.circular(12),
            onTap: onTap,
            child: Ink(
              decoration: BoxDecoration(
                color: t.surface2,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: t.border),
              ),
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 9),
              child: Row(
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodyMedium?.copyWith(
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        Text(
                          system,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: text.bodySmall?.copyWith(color: t.textMuted),
                        ),
                      ],
                    ),
                  ),
                  Icon(Icons.unfold_more, size: 18, color: t.textMuted),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// A filled count, for things that need attention.
class _CountPill extends StatelessWidget {
  const _CountPill({required this.count});

  final int count;

  @override
  Widget build(BuildContext context) {
    final t = ForgeTokens.of(context);
    return DecoratedBox(
      decoration: BoxDecoration(
        color: t.primary,
        borderRadius: BorderRadius.circular(99),
      ),
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 1),
        child: Text(
          '$count',
          style: TextStyle(
            color: t.onFill,
            fontSize: 12,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
    );
  }
}
