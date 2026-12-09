/// A read-only summary of one entry. The full entry page and editor come later.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../domain/campaign/provenance.dart';
import '../../domain/format/entity_ref.dart';
import '../campaign/campaign_controller.dart';
import 'badges.dart';

/// Shows [ref]. In players view only player-safe facts are included.
Future<void> showQuickLook(
  BuildContext context,
  CampaignController campaign,
  EntityRef ref,
) async {
  final entry = campaign.repo.index[ref];
  if (entry == null || (campaign.playersView && !entry.playersCanSee)) return;
  final players = campaign.playersView;
  final origin = campaign.repo.originOf(ref);
  // Links to DM-only entries would give away their names.
  List<String> names(Iterable<EntityRef> refs) => [
    for (final other in refs)
      if (campaign.repo.index[other] case final e?)
        if (!players || e.playersCanSee) e.name,
  ]..sort();
  final linked = names(entry.outgoing);
  final backlinks = names(campaign.repo.index.backlinks(ref));
  await showDialog<void>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(entry.name),
      content: SizedBox(
        width: 460,
        child: SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              if (!players)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Wrap(
                    spacing: 6,
                    children: [
                      VisibilityBadge(playersCanSee: entry.playersCanSee),
                      ProvenanceBadge(origin),
                    ],
                  ),
                ),
              if (entry.summary.isNotEmpty) Text(entry.summary),
              if (entry.tags.isNotEmpty) Text('Tags: ${entry.tags.join(', ')}'),
              if (linked.isNotEmpty) Text('Links to: ${linked.join(', ')}'),
              if (backlinks.isNotEmpty)
                Text('Linked from: ${backlinks.join(', ')}'),
              if (!players) Text('File: ${entry.path}'),
              if (!players && entry.errorCount > 0)
                Text('${entry.errorCount} problem(s) to fix in this file'),
            ],
          ),
        ),
      ),
      actions: [
        if (!players && origin == Origin.aiDraft)
          TextButton.icon(
            icon: const Icon(Icons.verified_outlined),
            label: const Text('Mark reviewed'),
            onPressed: () {
              unawaited(campaign.markReviewed([ref]));
              Navigator.of(context).pop();
            },
          ),
        TextButton(
          autofocus: true,
          onPressed: () => Navigator.of(context).pop(),
          child: const Text('Close'),
        ),
      ],
    ),
  );
}
