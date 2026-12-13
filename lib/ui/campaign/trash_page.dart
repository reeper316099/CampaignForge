/// Deleted entries.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../data/campaign_repo.dart';
import '../common/dialogs.dart';
import '../common/empty_state.dart';
import '../common/relative_time.dart';
import '../kit/forge_button.dart';
import '../kit/page_header.dart';
import '../theme/scale.dart';
import 'campaign_controller.dart';

/// Restore items or empty the trash.
class TrashPage extends StatelessWidget {
  /// Creates the page.
  const TrashPage({required this.campaign, super.key});

  /// State.
  final CampaignController campaign;

  Future<void> _empty(BuildContext context, int count) async {
    final sure = await askConfirm(
      context,
      title: 'Permanently delete $count item(s)?',
      message:
          'This empties the trash. It cannot be undone from the app, though '
          'recent backups may still hold copies.',
      confirm: 'Delete permanently',
    );
    if (sure) await campaign.emptyTrash();
  }

  @override
  Widget build(BuildContext context) {
    final items = campaign.repo.listTrash();
    if (items.isEmpty) {
      return const EmptyState(
        icon: Icons.delete_outline,
        title: 'The trash is empty',
      );
    }
    return ListView(
      padding: const EdgeInsets.all(Space.x3),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: Space.lg),
          child: PageHeader(
            title: 'Trash (${items.length})',
            description: 'Restore an entry, or empty the trash for good.',
            primary: ForgeButton(
              kind: ForgeButtonKind.danger,
              icon: Icons.delete_forever,
              label: 'Empty trash',
              onPressed: () => unawaited(_empty(context, items.length)),
            ),
          ),
        ),
        for (final item in items)
          ListTile(
            title: Text('${item.ref}'),
            subtitle: Text(
              'Deleted ${relativeDay(item.deletedAt, campaign.now())}',
            ),
            trailing: TextButton.icon(
              icon: const Icon(Icons.restore),
              label: const Text('Restore'),
              onPressed: () => unawaited(campaign.restore(item.id)),
            ),
          ),
      ],
    );
  }
}
