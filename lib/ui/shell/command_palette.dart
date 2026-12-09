/// Ctrl/Cmd+K: jump to an entry or run a command by typing.
library;

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/campaign/search.dart';
import '../campaign/campaign_controller.dart';
import '../campaign/entity_list.dart';
import '../entity/quick_look.dart';
import '../entity/type_icons.dart';

/// One line in the palette.
typedef _Item = ({IconData icon, String label, VoidCallback run});

/// Opens the palette over [campaign]. The chosen action runs after it closes.
Future<void> showCommandPalette(
  BuildContext context,
  CampaignController campaign, {
  required VoidCallback onToggleTheme,
  required VoidCallback onClose,
}) async {
  final chosen = await showDialog<VoidCallback>(
    context: context,
    builder: (_) => _Palette(campaign, context, onToggleTheme, onClose),
  );
  chosen?.call();
}

class _Palette extends StatefulWidget {
  const _Palette(this.campaign, this.page, this.onToggleTheme, this.onClose);

  final CampaignController campaign;
  final BuildContext page;
  final VoidCallback onToggleTheme;
  final VoidCallback onClose;

  @override
  State<_Palette> createState() => _PaletteState();
}

class _PaletteState extends State<_Palette> {
  String _query = '';
  int _highlight = 0;

  List<_Item> get _items {
    final c = widget.campaign;
    final players = c.playersView;
    final commands = <_Item>[
      (
        icon: Icons.home_outlined,
        label: 'Overview',
        run: () => c.go(const OverviewSection()),
      ),
      for (final type in c.repo.pack.types) ...[
        (
          icon: typeIcon(type.icon),
          label: 'Go to ${type.label} list',
          run: () => c.go(TypeSection(type.key)),
        ),
        if (!players)
          (
            icon: Icons.add,
            label: 'New ${type.label}',
            run: () => newEntry(widget.page, c, type.key),
          ),
      ],
      (
        icon: Icons.visibility_outlined,
        label: players ? 'Leave players view' : 'Players view',
        run: c.togglePlayersView,
      ),
      (icon: Icons.contrast, label: 'Toggle theme', run: widget.onToggleTheme),
      (icon: Icons.arrow_back, label: 'All campaigns', run: widget.onClose),
    ];
    final words = _query.trim().toLowerCase();
    if (words.isEmpty) return commands;
    return [
      for (final hit in search(
        c.repo.index,
        words,
        playersView: players,
      ).take(20))
        (
          icon: typeIcon(c.repo.pack.type(hit.entry.ref.type)?.icon),
          label: hit.entry.name,
          run: () => showQuickLook(widget.page, c, hit.entry.ref),
        ),
      for (final command in commands)
        if (command.label.toLowerCase().contains(words)) command,
    ];
  }

  void _run(_Item item) => Navigator.of(context).pop(item.run);

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final highlight = items.isEmpty ? 0 : _highlight.clamp(0, items.length - 1);
    void move(int by) {
      if (items.isEmpty) return;
      setState(() => _highlight = (highlight + by) % items.length);
    }

    return Dialog(
      alignment: Alignment.topCenter,
      child: SizedBox(
        width: 560,
        height: 420,
        // Arrow keys move the highlight while typing stays in the box.
        child: CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.arrowDown): () => move(1),
            const SingleActivator(LogicalKeyboardKey.arrowUp): () => move(-1),
          },
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.all(12),
                child: TextField(
                  autofocus: true,
                  decoration: const InputDecoration(
                    prefixIcon: Icon(Icons.search),
                    hintText: 'Search entries and commands',
                  ),
                  onChanged: (value) => setState(() {
                    _query = value;
                    _highlight = 0;
                  }),
                  onSubmitted: (_) {
                    if (items.isNotEmpty) _run(items[highlight]);
                  },
                ),
              ),
              Expanded(
                child: items.isEmpty
                    ? const Center(child: Text('No matches'))
                    : ListView.builder(
                        itemCount: items.length,
                        itemBuilder: (context, i) => ListTile(
                          dense: true,
                          selected: i == highlight,
                          leading: Icon(items[i].icon),
                          title: Text(items[i].label),
                          trailing: i == highlight
                              ? const Icon(Icons.keyboard_return, size: 16)
                              : null,
                          onTap: () => _run(items[i]),
                        ),
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
