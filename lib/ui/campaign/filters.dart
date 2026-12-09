/// The search box, filter menus, sort and view switches above a list.
library;

import 'package:material_ui/material_ui.dart';

import '../../domain/campaign/listing.dart';
import '../../domain/campaign/provenance.dart';
import '../entity/badges.dart';
import 'campaign_controller.dart';

/// A button that opens a menu of choices.
class _FilterMenu extends StatelessWidget {
  const _FilterMenu({
    required this.label,
    required this.icon,
    required this.children,
    this.active = false,
  });

  final String label;
  final IconData icon;
  final List<Widget> children;
  final bool active;

  @override
  Widget build(BuildContext context) => MenuAnchor(
    menuChildren: children,
    builder: (context, menu, _) => OutlinedButton.icon(
      // A check mark shows an active filter without relying on color.
      icon: Icon(active ? Icons.check : icon, size: 18),
      label: Text(label),
      onPressed: () => menu.isOpen ? menu.close() : menu.open(),
    ),
  );
}

/// Filters for the current section.
class ListToolbar extends StatefulWidget {
  /// Creates the toolbar.
  const ListToolbar({
    required this.campaign,
    required this.searchFocus,
    super.key,
  });

  /// State being filtered.
  final CampaignController campaign;

  /// Lets the Search shortcut jump here.
  final FocusNode searchFocus;

  @override
  State<ListToolbar> createState() => _ListToolbarState();
}

class _ListToolbarState extends State<ListToolbar> {
  late final _query = TextEditingController(text: widget.campaign.filter.query);

  @override
  void didUpdateWidget(ListToolbar old) {
    super.didUpdateWidget(old);
    // Filters are cleared when the section changes; follow that.
    final query = widget.campaign.filter.query;
    if (_query.text != query) _query.text = query;
  }

  @override
  void dispose() {
    _query.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.campaign;
    final filter = c.filter;
    final tags = {for (final e in c.allVisible) ...e.tags}.toList()..sort();
    Widget check(String label, bool on, ListFilter Function(bool) next) =>
        CheckboxMenuButton(
          value: on,
          closeOnActivate: false,
          onChanged: (value) => c.setFilter(next(value ?? false)),
          child: Text(label),
        );
    return Wrap(
      spacing: 8,
      runSpacing: 8,
      crossAxisAlignment: WrapCrossAlignment.center,
      children: [
        SizedBox(
          width: 200,
          child: TextField(
            controller: _query,
            focusNode: widget.searchFocus,
            decoration: const InputDecoration(
              isDense: true,
              prefixIcon: Icon(Icons.search),
              hintText: 'Search this list',
            ),
            onChanged: (value) => c.setFilter(c.filter.copyWith(query: value)),
          ),
        ),
        if (tags.isNotEmpty)
          _FilterMenu(
            label: 'Tags',
            icon: Icons.label_outline,
            active: filter.tags.isNotEmpty,
            children: [
              for (final tag in tags)
                check(
                  tag,
                  filter.tags.contains(tag),
                  (on) => filter.copyWith(
                    tags: on
                        ? {...filter.tags, tag}
                        : filter.tags.difference({tag}),
                  ),
                ),
            ],
          ),
        if (!c.playersView) ...[
          _FilterMenu(
            label: 'Origin',
            icon: Icons.auto_awesome,
            active: filter.origins.isNotEmpty,
            children: [
              for (final origin in Origin.values)
                check(
                  originLabel(origin),
                  filter.origins.contains(origin),
                  (on) => filter.copyWith(
                    origins: on
                        ? {...filter.origins, origin}
                        : filter.origins.difference({origin}),
                  ),
                ),
            ],
          ),
          _FilterMenu(
            label: 'Visibility',
            icon: Icons.visibility_outlined,
            active: filter.playersCanSee != null,
            children: [
              check(
                'DM only',
                filter.playersCanSee == false,
                (on) => filter.copyWith(playersCanSee: () => on ? false : null),
              ),
              check(
                'Players',
                filter.playersCanSee ?? false,
                (on) => filter.copyWith(playersCanSee: () => on ? true : null),
              ),
            ],
          ),
        ],
        _FilterMenu(
          label: 'Image',
          icon: Icons.image_outlined,
          active: filter.hasImage != null,
          children: [
            check(
              'Has an image',
              filter.hasImage ?? false,
              (on) => filter.copyWith(hasImage: () => on ? true : null),
            ),
            check(
              'No image',
              filter.hasImage == false,
              (on) => filter.copyWith(hasImage: () => on ? false : null),
            ),
          ],
        ),
        if (filter.isActive)
          TextButton(
            onPressed: () => c.setFilter(const ListFilter()),
            child: const Text('Clear filters'),
          ),
        DropdownButton<EntitySort>(
          value: c.sort,
          underline: const SizedBox.shrink(),
          items: const [
            DropdownMenuItem(value: EntitySort.name, child: Text('Name')),
            DropdownMenuItem(value: EntitySort.updated, child: Text('Updated')),
            DropdownMenuItem(value: EntitySort.created, child: Text('Created')),
          ],
          onChanged: (value) => c.setSort(value ?? c.sort),
        ),
        IconButton(
          tooltip: c.grid ? 'Show as a list' : 'Show as a grid',
          icon: Icon(c.grid ? Icons.view_list : Icons.grid_view),
          onPressed: () => c.setGrid(value: !c.grid),
        ),
      ],
    );
  }
}
