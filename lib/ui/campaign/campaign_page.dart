/// The open campaign: top bar, side rail and the current section.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../ai_studio/review_queue.dart';
import '../ai_studio/studio_page.dart';
import '../common/banners.dart';
import '../entity/entity_page.dart';
import '../kit/fade_slide_in.dart';
import '../kit/forge_badge.dart';
import '../theme/tokens.dart';
import 'campaign_controller.dart';
import 'campaign_sidebar.dart';
import 'campaign_top_bar.dart';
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
            Expanded(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CampaignSidebar(campaign: c, onBack: onBack),
                  Expanded(
                    child: Column(
                      children: [
                        CampaignTopBar(
                          campaign: c,
                          onPalette: onPalette,
                          onOpenSettings: onOpenSettings,
                        ),
                        if (c.playersView)
                          ColoredBox(
                            color: t.surface2,
                            child: const Padding(
                              padding: EdgeInsets.symmetric(
                                vertical: 4,
                                horizontal: 20,
                              ),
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
                            tone: BadgeTone.success,
                            actionLabel: c.noticeFolder == null
                                ? 'Dismiss'
                                : 'Show folder',
                            onAction: () => c.dismissNotice(open: true),
                          ),
                        if (c.exporting)
                          const LinearProgressIndicator(
                            semanticsLabel: 'Making the export',
                          ),
                        if (c.problem case final problem?)
                          NoticeBanner(
                            message: problem,
                            onAction: c.dismissProblem,
                          ),
                        if (!c.playersView && c.repo.notices.isNotEmpty)
                          NoticeBanner(
                            message: c.repo.notices
                                .map((i) => i.message)
                                .join(' · '),
                            icon: Icons.info_outline,
                            tone: BadgeTone.info,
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
                            tone: BadgeTone.warning,
                            actionLabel: 'Refresh',
                            onAction: () => unawaited(c.rescan()),
                          ),
                        Expanded(
                          // New key, new arrival: each screen eases in.
                          child: FadeSlideIn(
                            key: ValueKey<Object>(c.draft ?? c.section),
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
                                TypeSection() ||
                                StubsSection() => EntityListPage(
                                  campaign: c,
                                  searchFocus: searchFocus,
                                ),
                              },
                            },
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
      );
    },
  );
}
