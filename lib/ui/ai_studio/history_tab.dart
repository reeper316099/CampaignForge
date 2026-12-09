/// The History tab: past imports, their notes, and Undo.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../campaign/campaign_controller.dart';
import '../common/dialogs.dart';
import '../common/empty_state.dart';
import '../common/relative_time.dart';
import '../theme/tokens.dart';

/// Past imports, newest first.
class HistoryTab extends StatelessWidget {
  /// Creates the tab.
  const HistoryTab({required this.campaign, super.key});

  /// Campaign state.
  final CampaignController campaign;

  @override
  Widget build(BuildContext context) {
    final s = campaign.studio;
    final t = ForgeTokens.of(context);
    final history = s.history;
    if (history.isEmpty) {
      return const EmptyState(
        icon: Icons.history,
        title: 'No imports yet',
        message:
            'When you bring an AI reply into the campaign, it is listed '
            'here, with the AI\'s notes and an Undo button.',
      );
    }
    return ListView(
      padding: const EdgeInsets.all(20),
      children: [
        for (final r in history)
          Container(
            margin: const EdgeInsets.only(bottom: 10),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: t.surface,
              border: Border.all(color: t.border),
              borderRadius: BorderRadius.circular(t.radius),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '${r.label} · ${relativeDay(r.at, campaign.now())}',
                  style: Theme.of(context).textTheme.titleSmall,
                ),
                Text(
                  '${r.files.length} written · ${r.skipped} skipped'
                  '${r.undoneAt == null ? '' : ' · undone'}',
                ),
                if (r.notes.trim().isNotEmpty) ...[
                  const SizedBox(height: 6),
                  const Text('AI notes'),
                  SelectableText(r.notes),
                ],
                const SizedBox(height: 6),
                if (r.undoneAt == null)
                  OutlinedButton.icon(
                    icon: const Icon(Icons.undo),
                    label: const Text('Undo this import'),
                    onPressed: () async {
                      final ok = await askConfirm(
                        context,
                        title: 'Undo this import?',
                        message:
                            'New entries are removed and replaced ones are '
                            'restored. Anything you edited since is kept.',
                        confirm: 'Undo import',
                      );
                      if (ok) unawaited(s.undo(r.id));
                    },
                  ),
              ],
            ),
          ),
      ],
    );
  }
}
