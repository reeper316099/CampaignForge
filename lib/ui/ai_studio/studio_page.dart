/// The AI Studio: Prompt, Import and History.
library;

import 'package:material_ui/material_ui.dart';

import '../campaign/campaign_controller.dart';
import '../common/banners.dart';
import 'history_tab.dart';
import 'import_tab.dart';
import 'prompt_tab.dart';

/// Three tabs sharing one controller.
class StudioPage extends StatelessWidget {
  /// Creates the page.
  const StudioPage({required this.campaign, super.key});

  /// Campaign state.
  final CampaignController campaign;

  @override
  Widget build(BuildContext context) {
    final s = campaign.studio;
    return DefaultTabController(
      length: 3,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          const TabBar(
            tabs: [
              Tab(icon: Icon(Icons.edit_note), text: 'Prompt'),
              Tab(icon: Icon(Icons.move_to_inbox), text: 'Import'),
              Tab(icon: Icon(Icons.history), text: 'History'),
            ],
          ),
          ListenableBuilder(
            listenable: s,
            builder: (context, _) => s.message == null
                ? const SizedBox.shrink()
                : NoticeBanner(
                    message: s.message ?? '',
                    icon: Icons.info_outline,
                    onAction: s.dismissMessage,
                  ),
          ),
          Expanded(
            child: TabBarView(
              physics: const NeverScrollableScrollPhysics(),
              children: [
                PromptTab(campaign: campaign),
                ImportTab(campaign: campaign),
                ListenableBuilder(
                  listenable: s,
                  builder: (context, _) => HistoryTab(campaign: campaign),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
