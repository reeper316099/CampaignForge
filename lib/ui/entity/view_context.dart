/// What the read-only widgets need to know about their surroundings.
library;

import 'package:material_ui/material_ui.dart';

import '../../data/campaign_files.dart';
import '../../domain/format/entity_ref.dart';

/// Link and image resolution for one campaign.
class ViewContext {
  /// Creates it.
  const ViewContext({
    required this.files,
    required this.nameOf,
    required this.openEntry,
    required this.openLink,
  });

  /// The campaign folder.
  final CampaignFiles files;

  /// The name of an entry, or null if there is none.
  final String? Function(EntityRef ref) nameOf;

  /// Goes to an entry.
  final void Function(EntityRef ref) openEntry;

  /// Asks to open a web link.
  final void Function(BuildContext context, String href) openLink;
}
