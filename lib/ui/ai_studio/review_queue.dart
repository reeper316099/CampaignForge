/// The review queue: AI drafts waiting to be read, newest import first.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/campaign_repo.dart';
import '../../domain/campaign/entity_model.dart';
import '../../domain/campaign/provenance.dart';
import '../campaign/campaign_controller.dart';
import '../common/empty_state.dart';
import '../common/relative_time.dart';
import '../entity/badges.dart';
import '../kit/forge_button.dart';
import '../kit/page_header.dart';
import '../theme/scale.dart';
import '../theme/tokens.dart';

/// Lists AI drafts grouped by the import that made them.
class ReviewQueue extends StatelessWidget {
  /// Creates the page.
  const ReviewQueue({required this.campaign, super.key});

  /// Campaign state.
  final CampaignController campaign;

  @override
  Widget build(BuildContext context) {
    final c = campaign;
    final t = ForgeTokens.of(context);
    final text = Theme.of(context).textTheme;
    final entries = c.entries;
    final groups = <String, List<EntityEntry>>{};
    for (final e in entries) {
      groups
          .putIfAbsent(c.repo.provenanceOf(e.ref)?.importId ?? '', () => [])
          .add(e);
    }
    final history = {for (final r in c.repo.importHistory()) r.id: r};
    final ids = groups.keys.toList()
      ..sort((a, b) {
        final x = history[a]?.at ?? DateTime.fromMillisecondsSinceEpoch(0);
        final y = history[b]?.at ?? DateTime.fromMillisecondsSinceEpoch(0);
        return y.compareTo(x);
      });
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(
            Space.x3,
            Space.x3,
            Space.x3,
            Space.lg,
          ),
          child: PageHeader(
            title: 'Review (${entries.length})',
            description: 'Read what an AI wrote, then mark it reviewed.',
            primary: entries.isEmpty
                ? null
                : ForgeButton(
                    icon: Icons.done_all,
                    label: 'Mark all reviewed',
                    onPressed: () => unawaited(
                      c.markReviewed([for (final e in entries) e.ref]),
                    ),
                  ),
          ),
        ),
        Expanded(
          child: entries.isEmpty
              ? const EmptyState(
                  icon: Icons.inbox_outlined,
                  title: 'Nothing waiting for review',
                  message:
                      'Entries an AI wrote appear here until you read them '
                      'and mark them reviewed.',
                )
              : ListView(
                  padding: const EdgeInsets.all(20),
                  children: [
                    for (final id in ids) ...[
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              history[id] == null
                                  ? 'Imported earlier'
                                  : '${history[id]?.label} · '
                                        '${relativeDay(history[id]?.at ?? c.now(), c.now())}',
                              style: text.titleSmall,
                            ),
                          ),
                          TextButton(
                            onPressed: () => unawaited(
                              c.markReviewed([
                                for (final e
                                    in groups[id] ?? const <EntityEntry>[])
                                  e.ref,
                              ]),
                            ),
                            child: const Text(
                              'Mark all in this import reviewed',
                            ),
                          ),
                        ],
                      ),
                      for (final e in groups[id] ?? const <EntityEntry>[])
                        Card(
                          child: ListTile(
                            title: Text(e.name),
                            subtitle: Text(
                              '${c.repo.pack.type(e.ref.type)?.label ?? e.ref.type}'
                              ' · ${(e.errorCount + e.warningCount)} issue${e.errorCount + e.warningCount == 1 ? '' : 's'}',
                              style: TextStyle(color: t.textMuted),
                            ),
                            leading: const ProvenanceBadge(Origin.aiDraft),
                            trailing: TextButton(
                              onPressed: () =>
                                  unawaited(c.markReviewed([e.ref])),
                              child: const Text('Mark reviewed'),
                            ),
                            onTap: () => unawaited(c.openEntry(e.ref)),
                          ),
                        ),
                      const SizedBox(height: 12),
                    ],
                  ],
                ),
        ),
      ],
    );
  }
}
