/// The home screen. It lists campaigns and nothing else.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/campaign_library.dart';
import '../common/banners.dart';
import '../common/empty_state.dart';
import '../common/forge_card.dart';
import '../kit/fade_slide_in.dart';
import '../kit/forge_button.dart';
import '../kit/page_header.dart';
import '../shell/app_controller.dart';
import '../theme/scale.dart';
import '../theme/tokens.dart';
import 'campaign_card.dart';
import 'new_campaign_dialog.dart';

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

/// Card order.
enum _Sort { recent, name }

/// Asks for a folder and lists it.
Future<void> openExistingCampaign(AppController app) async {
  final folder = await app.platform.pickFolder(confirmLabel: 'Open campaign');
  if (folder != null) await app.openExisting(folder);
}

/// Campaign cards with search and sort.
class DashboardPage extends StatefulWidget {
  /// Creates the dashboard.
  const DashboardPage({
    required this.app,
    required this.onOpenSettings,
    required this.searchFocus,
    super.key,
  });

  /// State and actions.
  final AppController app;

  /// Opens settings.
  final VoidCallback onOpenSettings;

  /// Lets the Search shortcut jump to the box.
  final FocusNode searchFocus;

  @override
  State<DashboardPage> createState() => _DashboardPageState();
}

class _DashboardPageState extends State<DashboardPage> {
  String _query = '';
  _Sort _sort = _Sort.recent;

  List<CampaignCard> _shown(List<CampaignCard> cards) {
    final query = _query.trim().toLowerCase();
    final shown = [
      for (final card in cards)
        if (query.isEmpty ||
            card.title.toLowerCase().contains(query) ||
            (card.info?.description.toLowerCase().contains(query) ?? false))
          card,
    ];
    int byName(CampaignCard a, CampaignCard b) =>
        a.title.toLowerCase().compareTo(b.title.toLowerCase());
    final never = DateTime.utc(0);
    return shown..sort(
      (a, b) => switch (_sort) {
        _Sort.name => byName(a, b),
        _Sort.recent => switch ((b.lastOpened ?? never).compareTo(
          a.lastOpened ?? never,
        )) {
          0 => byName(a, b),
          final order => order,
        },
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final app = widget.app;
    final cards = app.cards;
    return Scaffold(
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              Space.x4,
              Space.x3,
              Space.x4,
              Space.lg,
            ),
            child: PageHeader(
              title: 'Campaign Forge',
              description: 'Your campaigns. Everything stays on this computer.',
              secondary: [
                ForgeIconButton(
                  tooltip: 'Open existing folder',
                  icon: Icons.folder_open,
                  onPressed: () => unawaited(openExistingCampaign(app)),
                ),
                ForgeIconButton(
                  tooltip: 'Settings',
                  icon: Icons.settings,
                  onPressed: widget.onOpenSettings,
                ),
              ],
            ),
          ),
          if (app.problem case final problem?)
            NoticeBanner(message: problem, onAction: app.dismissProblem),
          Expanded(
            child: switch ((app.opening, cards)) {
              (final opening?, _) => _Opening(app: app, opening: opening),
              (_, null) => const Center(
                child: CircularProgressIndicator(
                  semanticsLabel: 'Loading campaigns',
                ),
              ),
              (_, []) => _Welcome(app: app),
              (_, final cards?) => _grid(context, cards),
            },
          ),
        ],
      ),
    );
  }

  Widget _grid(BuildContext context, List<CampaignCard> cards) {
    final app = widget.app;
    final shown = _shown(cards);
    final t = ForgeTokens.of(context);
    // Bigger system text needs taller cards.
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
    return Column(
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(Space.x4, 0, Space.x4, 0),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  focusNode: widget.searchFocus,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Search campaigns',
                  ),
                  onChanged: (value) => setState(() => _query = value),
                ),
              ),
              const SizedBox(width: 12),
              SegmentedButton<_Sort>(
                segments: const [
                  ButtonSegment(value: _Sort.recent, label: Text('Recent')),
                  ButtonSegment(value: _Sort.name, label: Text('Name')),
                ],
                selected: {_sort},
                onSelectionChanged: (value) =>
                    setState(() => _sort = value.first),
              ),
            ],
          ),
        ),
        Expanded(
          child: GridView(
            padding: const EdgeInsets.all(Space.x4),
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 340,
              mainAxisExtent: 250 * scale,
              mainAxisSpacing: 16,
              crossAxisSpacing: 16,
            ),
            children: [
              ForgeCard(
                label: 'New campaign',
                onTap: () => unawaited(showNewCampaignDialog(context, app)),
                child: Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(Icons.add, size: 40, color: t.primary),
                      const Text('New campaign'),
                    ],
                  ),
                ),
              ),
              for (final (i, card) in shown.indexed)
                // Cards arrive one after another; only the first few stagger.
                FadeSlideIn(
                  key: ValueKey(card.path),
                  delay: Duration(milliseconds: 40 * (i < 6 ? i : 6)),
                  child: CampaignCardView(card: card, app: app),
                ),
              if (shown.isEmpty)
                const Center(child: Text('No campaign matches your search')),
            ],
          ),
        ),
      ],
    );
  }
}

/// Progress while a campaign loads.
class _Opening extends StatelessWidget {
  const _Opening({required this.app, required this.opening});

  final AppController app;
  final Opening opening;

  @override
  Widget build(BuildContext context) => Center(
    child: SizedBox(
      width: 360,
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(
            'Opening ${opening.title}',
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
          ),
          const SizedBox(height: 12),
          LinearProgressIndicator(
            value: opening.total == 0 ? null : opening.done / opening.total,
          ),
          const SizedBox(height: 8),
          if (opening.total > 0) Text('${opening.done} of ${opening.total}'),
          TextButton(onPressed: app.cancelOpening, child: const Text('Cancel')),
        ],
      ),
    ),
  );
}

/// The empty dashboard: how it works and where to start.
class _Welcome extends StatelessWidget {
  const _Welcome({required this.app});

  final AppController app;

  @override
  Widget build(BuildContext context) {
    final t = ForgeTokens.of(context);
    final text = Theme.of(context).textTheme;
    return EmptyState(
      icon: Icons.auto_stories,
      title: 'No campaigns yet',
      action: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 560),
        child: Column(
          children: [
            Wrap(
              spacing: 12,
              runSpacing: 8,
              alignment: WrapAlignment.center,
              children: [
                ForgeButton(
                  kind: ForgeButtonKind.primary,
                  onPressed: () =>
                      unawaited(showNewCampaignDialog(context, app)),
                  icon: Icons.add,
                  label: 'New campaign',
                ),
                ForgeButton(
                  onPressed: () => unawaited(openExistingCampaign(app)),
                  icon: Icons.folder_open,
                  label: 'Open existing folder',
                ),
              ],
            ),
            const SizedBox(height: 20),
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
                    Container(
                      padding: const EdgeInsets.all(Space.md),
                      decoration: BoxDecoration(
                        color: t.surface2,
                        borderRadius: BorderRadius.circular(Radii.md),
                      ),
                      child: Icon(icon, color: t.primary, size: 24),
                    ),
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
    );
  }
}
