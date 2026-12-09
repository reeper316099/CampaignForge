/// One campaign on the dashboard.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/campaign_files.dart';
import '../../data/campaign_library.dart';
import '../common/campaign_image.dart';
import '../common/dialogs.dart';
import '../common/forge_card.dart';
import '../common/relative_time.dart';
import '../shell/app_controller.dart';
import '../theme/palette.dart';
import '../theme/tokens.dart';

/// Menu entries of a card.
enum _CardAction { open, show, duplicate, remove, delete }

/// Cover, title, system, description, counts and menu.
class CampaignCardView extends StatelessWidget {
  /// Creates a card.
  const CampaignCardView({required this.card, required this.app, super.key});

  /// What to show.
  final CampaignCard card;

  /// Actions.
  final AppController app;

  Future<void> _locate() async {
    final folder = await app.platform.pickFolder(confirmLabel: 'Use folder');
    if (folder != null) await app.locate(card.path, folder);
  }

  Future<void> _act(BuildContext context, _CardAction action) async {
    switch (action) {
      case _CardAction.open:
        await app.open(card.path, card.title);
      case _CardAction.show:
        await app.showFolder(card.path);
      case _CardAction.duplicate:
        await app.duplicate(card.path);
      case _CardAction.remove:
        await app.remove(card.path);
      case _CardAction.delete:
        final sure = await askConfirm(
          context,
          title: 'Delete "${card.title}"?',
          message:
              'This permanently deletes campaign.yaml, entities, assets and '
              'the .forge folder (including backups and trash) in:\n'
              '${card.path}\n\nIt cannot be undone.',
          confirm: 'Delete files',
          typeToConfirm: card.title,
        );
        if (sure) await app.deleteFiles(card.path);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = ForgeTokens.of(context);
    final text = Theme.of(context).textTheme;
    final muted = text.bodySmall?.copyWith(color: t.textMuted);
    final info = card.info;
    final broken = card.problem != null;
    final stats = card.stats;
    final opened = card.lastOpened;
    Color tint(Color c) =>
        Color.alphaBlend(c.withValues(alpha: headerTintOpacity), t.surface);
    final total = stats?.counts.values.fold(0, (a, b) => a + b);

    return ForgeCard(
      label: broken ? '${card.title}, unavailable' : 'Open ${card.title}',
      onTap: () =>
          unawaited(broken ? _locate() : app.open(card.path, card.title)),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Container(
            height: 64,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(
              borderRadius: BorderRadius.vertical(
                top: Radius.circular(t.radius),
              ),
              gradient: LinearGradient(
                colors: [tint(t.secondary), tint(t.primary)],
              ),
            ),
            child: Stack(
              fit: StackFit.expand,
              children: [
                if (info?.cover case final cover? when !broken)
                  CampaignImage(
                    files: CampaignFiles(card.path),
                    path: cover,
                    label: 'Cover of ${card.title}',
                  ),
                Padding(
                  padding: const EdgeInsets.only(left: 12, right: 4),
                  child: Row(
                    children: [
                      // A backing keeps the icons readable over any picture.
                      CircleAvatar(
                        radius: 16,
                        backgroundColor: t.surface,
                        child: Icon(
                          broken ? Icons.link_off : Icons.auto_stories,
                          color: t.text,
                          size: 18,
                        ),
                      ),
                      const Spacer(),
                      Material(
                        color: t.surface,
                        shape: const CircleBorder(),
                        child: PopupMenuButton<_CardAction>(
                          tooltip: 'Actions for ${card.title}',
                          onSelected: (action) =>
                              unawaited(_act(context, action)),
                          itemBuilder: (context) => [
                            if (!broken) ...const [
                              PopupMenuItem(
                                value: _CardAction.open,
                                child: Text('Open'),
                              ),
                              PopupMenuItem(
                                value: _CardAction.show,
                                child: Text('Show in folder'),
                              ),
                              PopupMenuItem(
                                value: _CardAction.duplicate,
                                child: Text('Duplicate'),
                              ),
                            ],
                            const PopupMenuItem(
                              value: _CardAction.remove,
                              child: Text('Remove from dashboard'),
                            ),
                            if (!broken)
                              const PopupMenuItem(
                                value: _CardAction.delete,
                                child: Text('Delete files…'),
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
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(14),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    card.title,
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: text.titleMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (info != null)
                    Text(
                      app.packName(info.packId),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: muted,
                    ),
                  const SizedBox(height: 6),
                  Expanded(
                    child: Text(
                      broken
                          ? 'Unavailable: ${card.problem}'
                          : info?.description ?? '',
                      overflow: TextOverflow.fade,
                      style: text.bodyMedium,
                    ),
                  ),
                  if (broken)
                    Wrap(
                      spacing: 8,
                      children: [
                        OutlinedButton(
                          onPressed: () => unawaited(_locate()),
                          child: const Text('Locate…'),
                        ),
                        TextButton(
                          onPressed: () => unawaited(app.remove(card.path)),
                          child: const Text('Remove'),
                        ),
                      ],
                    )
                  else ...[
                    Wrap(
                      spacing: 6,
                      runSpacing: 4,
                      children: [
                        if (total != null)
                          _Chip(Icons.article_outlined, '$total entries'),
                        if (stats != null && stats.toReview > 0)
                          _Chip(
                            Icons.rate_review_outlined,
                            '${stats.toReview} to review',
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Text(
                      opened == null
                          ? 'Not opened yet'
                          : 'Opened ${relativeDay(opened, app.now())}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: muted,
                    ),
                  ],
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// A small labelled count.
class _Chip extends StatelessWidget {
  const _Chip(this.icon, this.label);

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    final t = ForgeTokens.of(context);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
      decoration: BoxDecoration(
        color: t.surface2,
        borderRadius: BorderRadius.circular(t.radius),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: t.textMuted),
          const SizedBox(width: 4),
          Flexible(
            child: Text(
              label,
              overflow: TextOverflow.ellipsis,
              style: Theme.of(context).textTheme.labelMedium,
            ),
          ),
        ],
      ),
    );
  }
}
