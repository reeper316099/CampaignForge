/// The open campaign: top bar, side rail and the current section.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../ai_studio/review_queue.dart';
import '../ai_studio/studio_page.dart';
import '../common/banners.dart';
import '../common/forge_header.dart';
import '../entity/entity_page.dart';
import '../entity/type_icons.dart';
import '../theme/tokens.dart';
import 'campaign_controller.dart';
import 'entity_list.dart';
import 'overview_page.dart';
import 'trash_page.dart';

/// The campaign screen.
class CampaignPage extends StatelessWidget {
  /// Creates the page.
  const CampaignPage({
    required this.campaign,
    required this.onBack,
    required this.onPalette,
    required this.onOpenSettings,
    required this.searchFocus,
    super.key,
  });

  /// State.
  final CampaignController campaign;

  /// Return to the dashboard.
  final VoidCallback onBack;

  /// Open the command palette.
  final VoidCallback onPalette;

  /// Open settings.
  final VoidCallback onOpenSettings;

  /// Focused by the Search shortcut.
  final FocusNode searchFocus;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: campaign,
    builder: (context, _) {
      final c = campaign;
      final t = ForgeTokens.of(context);
      return Scaffold(
        body: Column(
          children: [
            ForgeHeader(
              title: c.repo.info.title,
              leading: IconButton(
                tooltip: 'All campaigns',
                icon: const Icon(Icons.arrow_back),
                onPressed: onBack,
              ),
              actions: [
                IconButton(
                  tooltip: 'Command palette',
                  icon: const Icon(Icons.search),
                  onPressed: onPalette,
                ),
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
            ),
            if (c.playersView)
              ColoredBox(
                color: t.surface2,
                child: const Padding(
                  padding: EdgeInsets.symmetric(vertical: 4, horizontal: 20),
                  child: Row(
                    children: [
                      Icon(Icons.visibility, size: 16),
                      SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          'Players view: DM-only entries and preparation are '
                          'hidden.',
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            if (c.notice case final notice?)
              NoticeBanner(
                message: notice,
                icon: Icons.check_circle_outline,
                actionLabel: c.noticeFolder == null ? 'Dismiss' : 'Show folder',
                onAction: () => c.dismissNotice(open: true),
              ),
            if (c.exporting)
              const LinearProgressIndicator(
                semanticsLabel: 'Making the export',
              ),
            if (c.problem case final problem?)
              NoticeBanner(message: problem, onAction: c.dismissProblem),
            if (!c.playersView && c.repo.notices.isNotEmpty)
              NoticeBanner(
                message: c.repo.notices.map((i) => i.message).join(' · '),
                icon: Icons.info_outline,
                onAction: () {
                  c.repo.notices.clear();
                  c.dismissProblem();
                },
              ),
            if (!c.watching)
              NoticeBanner(
                message:
                    'Changes made outside the app are not detected here. Use '
                    'Refresh after editing files elsewhere.',
                icon: Icons.sync_problem,
                actionLabel: 'Refresh',
                onAction: () => unawaited(c.rescan()),
              ),
            Expanded(
              child: Row(
                children: [
                  _Rail(campaign: c),
                  Expanded(
                    child: switch (c.draft) {
                      final draft? => EntityPage(
                        key: ValueKey(draft),
                        campaign: c,
                        draft: draft,
                      ),
                      null => switch (c.section) {
                        OverviewSection() => OverviewPage(campaign: c),
                        TrashSection() => TrashPage(campaign: c),
                        StudioSection() => StudioPage(campaign: c),
                        ReviewSection() => ReviewQueue(campaign: c),
                        TypeSection() || StubsSection() => EntityListPage(
                          campaign: c,
                          searchFocus: searchFocus,
                        ),
                      },
                    },
                  ),
                ],
              ),
            ),
          ],
        ),
      );
    },
  );
}

/// The side rail.
class _Rail extends StatelessWidget {
  const _Rail({required this.campaign});

  final CampaignController campaign;

  @override
  Widget build(BuildContext context) {
    final c = campaign;
    final t = ForgeTokens.of(context);
    final counts = c.counts;
    Widget item(
      IconData icon,
      String label,
      Section section, {
      int? count,
      bool indent = false,
    }) => ListTile(
      dense: true,
      contentPadding: EdgeInsets.only(left: indent ? 28 : 12, right: 12),
      horizontalTitleGap: 10,
      // While an entry is open, its type is where you are.
      selected: switch (c.draft) {
        final draft? => section == TypeSection(draft.ref.type),
        null => c.section == section,
      },
      selectedTileColor: t.surface2,
      leading: Icon(icon, size: 20),
      title: Text(label, maxLines: 1, overflow: TextOverflow.ellipsis),
      trailing: count == null || count == 0 ? null : Text('$count'),
      onTap: () => c.go(section),
    );
    return Container(
      width: 220,
      decoration: BoxDecoration(
        color: t.surface,
        border: Border(right: BorderSide(color: t.border)),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: ListView(
          children: [
            item(Icons.home_outlined, 'Overview', const OverviewSection()),
            if (!c.playersView) ...[
              item(
                Icons.crop_square,
                'Stubs',
                const StubsSection(),
                count: c.stubCount,
                indent: true,
              ),
              item(
                Icons.delete_outline,
                'Trash',
                const TrashSection(),
                indent: true,
              ),
              item(Icons.auto_awesome, 'AI Studio', const StudioSection()),
              item(
                Icons.rate_review_outlined,
                'Review',
                const ReviewSection(),
                count: c.reviewCount,
              ),
            ],
            const Divider(),
            for (final type in c.repo.pack.types)
              item(
                typeIcon(type.icon),
                type.label,
                TypeSection(type.key),
                count: counts[type.key],
              ),
          ],
        ),
      ),
    );
  }
}
