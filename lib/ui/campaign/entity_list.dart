/// A filterable grid or list of entries with bulk actions.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../domain/campaign/entity_model.dart';
import '../common/campaign_image.dart';
import '../common/dialogs.dart';
import '../common/empty_state.dart';
import '../common/forge_card.dart';
import '../entity/badges.dart';
import '../entity/type_icons.dart';
import '../kit/forge_button.dart';
import '../kit/page_header.dart';
import '../theme/scale.dart';
import '../theme/tokens.dart';
import 'campaign_controller.dart';
import 'filters.dart';

final RegExp _tag = RegExp(r'^[a-z0-9][a-z0-9-]*$');

/// Asks for a name and creates an entry of [type].
Future<void> newEntry(
  BuildContext context,
  CampaignController campaign,
  String type,
) async {
  final label = campaign.repo.pack.type(type)?.label ?? type;
  final name = await askText(
    context,
    title: 'New $label',
    label: 'Name',
    confirm: 'Create',
    validate: (value) =>
        value.length > 120 ? 'Use at most 120 characters' : null,
  );
  if (name != null) await campaign.createEntity(type, name);
}

/// The list part of the Type, Review and Stubs sections.
class EntityListPage extends StatelessWidget {
  /// Creates the page.
  const EntityListPage({
    required this.campaign,
    required this.searchFocus,
    super.key,
  });

  /// State.
  final CampaignController campaign;

  /// Focused by the Search shortcut.
  final FocusNode searchFocus;

  @override
  Widget build(BuildContext context) {
    final c = campaign;
    final entries = c.entries;
    final type = switch (c.section) {
      TypeSection(:final type) => type,
      _ => null,
    };
    final label = type == null ? null : c.repo.pack.type(type)?.label;
    final heading = switch (c.section) {
      TypeSection() => label ?? '',
      ReviewSection() => 'Review',
      StubsSection() => 'Stubs',
      OverviewSection() || TrashSection() || StudioSection() => '',
    };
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
            title: '$heading (${entries.length})',
            secondary: [
              if (c.section is ReviewSection && entries.isNotEmpty)
                ForgeButton(
                  icon: Icons.done_all,
                  label: 'Mark all reviewed',
                  onPressed: () => unawaited(
                    c.markReviewed([for (final e in entries) e.ref]),
                  ),
                ),
            ],
            primary: type != null && !c.playersView
                ? ForgeButton(
                    kind: ForgeButtonKind.primary,
                    icon: Icons.add,
                    label: 'New $label',
                    onPressed: () => unawaited(newEntry(context, c, type)),
                  )
                : null,
          ),
        ),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: Space.x3),
          child: ListToolbar(campaign: c, searchFocus: searchFocus),
        ),
        if (c.selected.isNotEmpty) _BulkBar(campaign: c),
        Expanded(
          child: entries.isEmpty
              ? EmptyState(
                  icon: Icons.inbox_outlined,
                  title: c.filter.isActive
                      ? 'Nothing matches these filters'
                      : switch (c.section) {
                          ReviewSection() => 'Nothing waiting for review',
                          StubsSection() => 'No stubs',
                          _ => 'Nothing here yet',
                        },
                )
              : _entries(context, entries),
        ),
      ],
    );
  }

  Widget _entries(BuildContext context, List<EntityEntry> entries) {
    final scale = MediaQuery.textScalerOf(context).scale(1).clamp(1.0, 2.0);
    Widget item(int i, {required bool grid}) => EntityCard(
      key: ValueKey(entries[i].ref),
      campaign: campaign,
      entry: entries[i],
      grid: grid,
    );
    // Builders only create what is on screen, so long lists stay fast.
    return campaign.grid
        ? GridView.builder(
            padding: const EdgeInsets.all(Space.x3),
            gridDelegate: SliverGridDelegateWithMaxCrossAxisExtent(
              maxCrossAxisExtent: 320,
              mainAxisExtent: 150 * scale,
              mainAxisSpacing: 12,
              crossAxisSpacing: 12,
            ),
            itemCount: entries.length,
            itemBuilder: (context, i) => item(i, grid: true),
          )
        : ListView.separated(
            padding: const EdgeInsets.all(Space.x3),
            itemCount: entries.length,
            separatorBuilder: (_, _) => const SizedBox(height: 8),
            itemBuilder: (context, i) => item(i, grid: false),
          );
  }
}

/// One entry as a card or a row.
class EntityCard extends StatelessWidget {
  /// Creates the card.
  const EntityCard({
    required this.campaign,
    required this.entry,
    required this.grid,
    super.key,
  });

  /// State.
  final CampaignController campaign;

  /// What to show.
  final EntityEntry entry;

  /// Card layout instead of row layout.
  final bool grid;

  @override
  Widget build(BuildContext context) {
    final t = ForgeTokens.of(context);
    final text = Theme.of(context).textTheme;
    final c = campaign;
    final selected = c.selected.contains(entry.ref);
    final summary = Text(
      entry.summary,
      maxLines: grid ? 2 : 1,
      overflow: TextOverflow.ellipsis,
      style: text.bodyMedium?.copyWith(color: t.textMuted),
    );
    final name = Text(
      entry.name,
      maxLines: 1,
      overflow: TextOverflow.ellipsis,
      style: text.titleMedium,
    );
    final badges = [
      if (!c.playersView) ...[
        VisibilityBadge(playersCanSee: entry.playersCanSee),
        ProvenanceBadge(c.repo.originOf(entry.ref)),
      ],
    ];
    final typeMark = Container(
      width: 40,
      height: 40,
      decoration: BoxDecoration(
        color: t.surface2,
        borderRadius: BorderRadius.circular(Radii.md),
      ),
      child: Icon(
        typeIcon(c.repo.pack.type(entry.ref.type)?.icon),
        color: t.primary,
        size: 20,
      ),
    );
    final picture = entry.portrait;
    final Widget plain = picture == null
        ? typeMark
        : ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: SizedBox.square(
              dimension: 40,
              child: CampaignImage(
                files: c.repo.files,
                path: picture,
                label: 'Picture of ${entry.name}',
              ),
            ),
          );
    final icon = c.pins.contains(entry.ref) && !c.playersView
        ? Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.push_pin, size: 14, semanticLabel: 'Pinned'),
              const SizedBox(width: 4),
              plain,
            ],
          )
        : plain;
    // Players view is read only, so there is nothing to tick.
    final tick = c.playersView
        ? const SizedBox.shrink()
        : Checkbox(
            value: selected,
            semanticLabel: 'Select ${entry.name}',
            onChanged: (_) => c.toggleSelected(entry.ref),
          );
    return ForgeCard(
      label: 'Open ${entry.name}',
      selected: selected,
      onTap: () => unawaited(c.openEntry(entry.ref)),
      child: Padding(
        padding: const EdgeInsets.fromLTRB(12, 8, 8, 8),
        child: grid
            ? Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      icon,
                      const SizedBox(width: 8),
                      Expanded(child: name),
                      tick,
                    ],
                  ),
                  Expanded(child: summary),
                  Wrap(spacing: 6, runSpacing: 4, children: badges),
                ],
              )
            : Row(
                children: [
                  icon,
                  const SizedBox(width: 12),
                  Expanded(flex: 2, child: name),
                  Expanded(flex: 3, child: summary),
                  for (final badge in badges)
                    Padding(
                      padding: const EdgeInsets.only(left: 8),
                      child: badge,
                    ),
                  tick,
                ],
              ),
      ),
    );
  }
}

/// Actions for the ticked entries.
class _BulkBar extends StatelessWidget {
  const _BulkBar({required this.campaign});

  final CampaignController campaign;

  Future<void> _tagAction(
    BuildContext context,
    String title,
    Future<void> Function(String) apply,
  ) async {
    final tag = await askText(
      context,
      title: title,
      label: 'Tag',
      confirm: 'Apply',
      validate: (v) =>
          _tag.hasMatch(v) ? null : 'Use lowercase letters, digits and hyphens',
    );
    if (tag != null) await apply(tag);
  }

  Future<void> _trash(BuildContext context) async {
    final count = campaign.selected.length;
    final sure = await askConfirm(
      context,
      title: 'Move $count to the trash?',
      message: 'You can restore them from Trash. A backup is made first.',
      confirm: 'Move to trash',
    );
    if (sure) await campaign.trashSelected();
  }

  @override
  Widget build(BuildContext context) {
    final c = campaign;
    return Padding(
      padding: const EdgeInsets.fromLTRB(20, 8, 20, 0),
      child: Wrap(
        spacing: 8,
        runSpacing: 4,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          Text('${c.selected.length} selected'),
          TextButton(
            onPressed: () => c.selectAll(value: true),
            child: const Text('Select all'),
          ),
          TextButton(
            onPressed: () => c.selectAll(value: false),
            child: const Text('Clear'),
          ),
          OutlinedButton(
            onPressed: () =>
                unawaited(_tagAction(context, 'Add a tag', c.addTag)),
            child: const Text('Add tag'),
          ),
          OutlinedButton(
            onPressed: () =>
                unawaited(_tagAction(context, 'Remove a tag', c.removeTag)),
            child: const Text('Remove tag'),
          ),
          OutlinedButton(
            onPressed: () => unawaited(c.setVisibility(playersCanSee: false)),
            child: const Text('Make DM only'),
          ),
          OutlinedButton(
            onPressed: () => unawaited(c.setVisibility(playersCanSee: true)),
            child: const Text('Show to players'),
          ),
          OutlinedButton.icon(
            icon: const Icon(Icons.delete_outline),
            label: const Text('Trash'),
            onPressed: () => unawaited(_trash(context)),
          ),
        ],
      ),
    );
  }
}
