/// DEVELOPMENT ONLY. Every component in every state, in both themes.
///
/// Not part of the shipped app: only `lib/gallery_main.dart` and tests import
/// this file, so release builds of `lib/main.dart` leave it out. Run it with
/// `flutter run -t lib/gallery_main.dart -d macos`.
library;

import 'package:material_ui/material_ui.dart';

import '../common/banners.dart';
import '../common/empty_state.dart';
import '../common/forge_card.dart';
import '../theme/palette.dart';
import '../theme/scale.dart';
import '../theme/theme.dart';
import '../theme/tokens.dart';
import 'forge_badge.dart';
import 'forge_button.dart';
import 'page_header.dart';
import 'skeleton.dart';

/// The gallery app, with a light/dark switch.
class GalleryApp extends StatefulWidget {
  /// Creates the app. [startDark] picks the first theme.
  const GalleryApp({this.startDark = true, super.key});

  /// First theme.
  final bool startDark;

  @override
  State<GalleryApp> createState() => _GalleryAppState();
}

class _GalleryAppState extends State<GalleryApp> {
  late bool _dark = widget.startDark;

  @override
  Widget build(BuildContext context) => MaterialApp(
    title: 'Campaign Forge component gallery',
    debugShowCheckedModeBanner: false,
    theme: buildForgeTheme(Brightness.light),
    darkTheme: buildForgeTheme(Brightness.dark),
    themeMode: _dark ? ThemeMode.dark : ThemeMode.light,
    home: GalleryPage(
      dark: _dark,
      onToggle: () => setState(() => _dark = !_dark),
    ),
  );
}

/// The scrolling page of components.
class GalleryPage extends StatelessWidget {
  /// Creates the page.
  const GalleryPage({required this.dark, required this.onToggle, super.key});

  /// Whether the dark theme is showing.
  final bool dark;

  /// Switches theme.
  final VoidCallback onToggle;

  @override
  Widget build(BuildContext context) {
    final t = ForgeTokens.of(context);
    return Scaffold(
      body: Column(
        children: [
          NoticeBanner(
            message: 'Development only: the component gallery is not part of the app.',
            icon: Icons.construction,
            tone: BadgeTone.warning,
            actionLabel: dark ? 'Show light' : 'Show dark',
            onAction: onToggle,
          ),
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(Space.x3),
              children: [
                const PageHeader(
                  title: 'Component gallery',
                  description: 'Every shared component and its states. Tab through to see focus rings.',
                ),
                const SizedBox(height: Space.x3),
                _Colors(dark: dark),
                const _TypeScale(),
                const _Buttons(),
                const _Badges(),
                const _Inputs(),
                const _Cards(),
                const _Feedback(),
                const _Loading(),
                const _Overlays(),
                const _Tables(),
                SizedBox(height: t.radius),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// A titled block of the gallery.
class _Section extends StatelessWidget {
  const _Section(this.title, this.children);

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final t = ForgeTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.x4),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Semantics(
            header: true,
            child: Text(title, style: Theme.of(context).textTheme.titleLarge),
          ),
          Divider(color: t.line, height: Space.x3),
          ...children,
        ],
      ),
    );
  }
}

/// A labelled row of items.
class _Row extends StatelessWidget {
  const _Row(this.label, this.children);

  final String label;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    final t = ForgeTokens.of(context);
    return Padding(
      padding: const EdgeInsets.only(bottom: Space.lg),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.center,
        children: [
          SizedBox(
            width: 140,
            child: Text(
              label,
              style: Theme.of(context).textTheme.bodySmall
                  ?.copyWith(color: t.textMuted),
            ),
          ),
          Expanded(
            child: Wrap(
              spacing: Space.md,
              runSpacing: Space.md,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: children,
            ),
          ),
        ],
      ),
    );
  }
}

class _Colors extends StatelessWidget {
  const _Colors({required this.dark});

  final bool dark;

  @override
  Widget build(BuildContext context) {
    final p = dark ? darkPalette : lightPalette;
    final t = ForgeTokens.of(context);
    final swatches = <(String, int)>[
      ('bg', p.bg),
      ('surface', p.surface),
      ('surface2', p.surface2),
      ('surface3', p.surface3),
      ('line', p.line),
      ('border', p.border),
      ('text', p.text),
      ('textMuted', p.textMuted),
      ('primary', p.primary),
      ('secondary', p.secondary),
      ('accent', p.accent),
      ('success', p.success),
      ('warning', p.warning),
      ('danger', p.danger),
      ('info', p.info),
    ];
    return _Section('Color roles', [
      Wrap(
        spacing: Space.md,
        runSpacing: Space.md,
        children: [
          for (final (name, value) in swatches)
            SizedBox(
              width: 120,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Container(
                    height: Space.x5,
                    decoration: BoxDecoration(
                      color: Color(
                        0xFF000000 | value,
                      ), // design-ok: raw palette swatch
                      borderRadius: BorderRadius.circular(Radii.sm),
                      border: Border.all(color: t.border),
                    ),
                  ),
                  const SizedBox(height: Space.xs),
                  Text(name, style: Theme.of(context).textTheme.labelMedium),
                  Text(
                    '#${value.toRadixString(16).padLeft(6, '0').toUpperCase()}',
                    style: Theme.of(context).textTheme.bodySmall,
                  ),
                ],
              ),
            ),
        ],
      ),
    ]);
  }
}

class _TypeScale extends StatelessWidget {
  const _TypeScale();

  @override
  Widget build(BuildContext context) {
    final x = Theme.of(context).textTheme;
    final rows = <(String, TextStyle?)>[
      ('Display (headlineLarge)', x.headlineLarge),
      ('Page title (headlineMedium)', x.headlineMedium),
      ('Section (titleLarge)', x.titleLarge),
      ('Card title (titleMedium)', x.titleMedium),
      ('Body (bodyMedium)', x.bodyMedium),
      ('Reading (bodyLarge)', x.bodyLarge),
      ('Caption (bodySmall)', x.bodySmall),
      ('OVERLINE (labelSmall)', x.labelSmall),
    ];
    return _Section('Type scale', [
      for (final (name, style) in rows)
        Padding(
          padding: const EdgeInsets.only(bottom: Space.sm),
          child: Text('$name: The salt ledger, 0123456789', style: style),
        ),
      Text(
        'Tabular numbers: 1,111  2,222  8,888',
        style: Theme.of(context).textTheme.bodyMedium
            ?.copyWith(fontFeatures: const [FontFeature.tabularFigures()]),
      ),
    ]);
  }
}

class _Buttons extends StatelessWidget {
  const _Buttons();

  @override
  Widget build(BuildContext context) {
    void noop() {}
    return _Section('Buttons', [
      for (final kind in ForgeButtonKind.values)
        _Row(kind.name, [
          ForgeButton(label: 'Default', kind: kind, onPressed: noop),
          ForgeButton(
            label: 'With icon',
            kind: kind,
            icon: Icons.add,
            onPressed: noop,
          ),
          ForgeButton(label: 'Disabled', kind: kind, onPressed: null),
          ForgeButton(
            label: 'Loading',
            kind: kind,
            loading: true,
            onPressed: noop,
          ),
          SizedBox(
            width: 160,
            child: ForgeButton(
              label: 'A very long label that must not overflow',
              kind: kind,
              onPressed: noop,
            ),
          ),
        ]),
      _Row('icon buttons', [
        ForgeIconButton(
          icon: Icons.settings,
          tooltip: 'Settings',
          onPressed: noop,
        ),
        ForgeIconButton(
          icon: Icons.push_pin,
          tooltip: 'Pinned',
          selected: true,
          onPressed: noop,
        ),
        const ForgeIconButton(
          icon: Icons.delete_outline,
          tooltip: 'Delete',
          onPressed: null,
        ),
      ]),
    ]);
  }
}

class _Badges extends StatelessWidget {
  const _Badges();

  @override
  Widget build(BuildContext context) => _Section('Badges and avatars', [
    _Row('tones', [
      for (final tone in BadgeTone.values)
        ForgeBadge(label: tone.name, icon: Icons.circle_outlined, tone: tone),
    ]),
    const _Row('long text', [
      SizedBox(
        width: 160,
        child: ForgeBadge(
          label: 'An extremely long badge label',
          icon: Icons.label_outline,
          tone: BadgeTone.accent,
        ),
      ),
    ]),
    const _Row('avatars', [
      ForgeAvatar('Marta Ironvale'),
      ForgeAvatar('Odo Fennick', size: 32),
      ForgeAvatar('Sister Wren', size: 56),
    ]),
  ]);
}

class _Inputs extends StatefulWidget {
  const _Inputs();

  @override
  State<_Inputs> createState() => _InputsState();
}

class _InputsState extends State<_Inputs> {
  bool _check = true;
  bool _switch = true;
  int _radio = 0;
  double _slider = 0.4;
  String _segment = 'a';

  @override
  Widget build(BuildContext context) => _Section('Inputs and controls', [
    _Row('text fields', [
      const SizedBox(
        width: 240,
        child: TextField(decoration: InputDecoration(labelText: 'Default')),
      ),
      const SizedBox(
        width: 240,
        child: TextField(
          decoration: InputDecoration(
            labelText: 'With helper',
            helperText: 'Lowercase letters',
          ),
        ),
      ),
      const SizedBox(
        width: 240,
        child: TextField(
          decoration: InputDecoration(
            labelText: 'With error',
            errorText: 'Use lowercase only',
          ),
        ),
      ),
      const SizedBox(
        width: 240,
        child: TextField(
          enabled: false,
          decoration: InputDecoration(labelText: 'Disabled'),
        ),
      ),
      SizedBox(
        width: 240,
        child: TextField(
          controller: TextEditingController(
            text:
                'A very long value that keeps going past the end of the field',
          ),
          decoration: const InputDecoration(labelText: 'Long value'),
        ),
      ),
    ]),
    _Row('selection', [
      Checkbox(
        value: _check,
        onChanged: (v) => setState(() => _check = v ?? false),
      ),
      const Checkbox(value: false, onChanged: null),
      for (var i = 0; i < 2; i++)
        Radio<int>(
          value: i,
          // ignore: deprecated_member_use
          groupValue: _radio,
          // ignore: deprecated_member_use
          onChanged: (v) => setState(() => _radio = v ?? 0),
        ),
      Switch(value: _switch, onChanged: (v) => setState(() => _switch = v)),
      const Switch(value: false, onChanged: null),
      SizedBox(
        width: 200,
        child: Slider(
          value: _slider,
          onChanged: (v) => setState(() => _slider = v),
        ),
      ),
    ]),
    _Row('segmented', [
      SegmentedButton<String>(
        segments: const [
          ButtonSegment(value: 'a', label: Text('Recent')),
          ButtonSegment(value: 'b', label: Text('Name')),
        ],
        selected: {_segment},
        onSelectionChanged: (s) => setState(() => _segment = s.first),
      ),
      const FilterChip(
        label: Text('Filter'),
        selected: false,
        onSelected: _ignore,
      ),
      const FilterChip(
        label: Text('Selected'),
        selected: true,
        onSelected: _ignore,
      ),
    ]),
    DefaultTabController(
      length: 3,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const SizedBox(
            width: 400,
            child: TabBar(
              tabs: [
                Tab(text: 'Prompt'),
                Tab(text: 'Import'),
                Tab(text: 'History'),
              ],
            ),
          ),
        ],
      ),
    ),
  ]);
}

void _ignore(bool _) {}

class _Cards extends StatelessWidget {
  const _Cards();

  @override
  Widget build(BuildContext context) {
    Widget card(String label, {bool selected = false}) => SizedBox(
      width: 260,
      child: ForgeCard(
        label: label,
        selected: selected,
        onTap: () {},
        child: Padding(
          padding: const EdgeInsets.all(Space.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(label, style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: Space.sm),
              const Text('Hover, focus (Tab) or click to see each state.'),
            ],
          ),
        ),
      ),
    );
    return _Section('Cards', [
      Wrap(
        spacing: Space.lg,
        runSpacing: Space.lg,
        children: [card('Resting card'), card('Selected card', selected: true)],
      ),
    ]);
  }
}

class _Feedback extends StatelessWidget {
  const _Feedback();

  @override
  Widget build(BuildContext context) => _Section('Banners and empty states', [
    Column(
      children: [
        for (final (tone, icon, text) in <(BadgeTone, IconData, String)>[
          (BadgeTone.info, Icons.info_outline, 'Information: nothing to do.'),
          (
            BadgeTone.success,
            Icons.check_circle_outline,
            'Success: the export is ready.',
          ),
          (
            BadgeTone.warning,
            Icons.sync_problem,
            'Warning: changes outside the app are not detected.',
          ),
          (
            BadgeTone.danger,
            Icons.error_outline,
            'Error: the file could not be saved.',
          ),
        ])
          NoticeBanner(message: text, icon: icon, tone: tone, onAction: () {}),
      ],
    ),
    const SizedBox(height: Space.x2),
    const SizedBox(
      height: 220,
      child: EmptyState(
        icon: Icons.auto_stories,
        title: 'Nothing here yet',
        message: 'Pick a type on the left to add one.',
      ),
    ),
  ]);
}

class _Loading extends StatelessWidget {
  const _Loading();

  @override
  Widget build(BuildContext context) => const _Section('Loading', [
    _Row('skeleton', [
      Skeleton(width: 240, height: 24),
      Skeleton(width: 160),
      Skeleton(width: 56, height: 56, radius: Radii.md),
    ]),
    _Row('progress', [
      SizedBox(width: 240, child: LinearProgressIndicator(value: 0.6)),
      SizedBox(width: 240, child: LinearProgressIndicator()),
      CircularProgressIndicator(),
    ]),
  ]);
}

class _Overlays extends StatelessWidget {
  const _Overlays();

  @override
  Widget build(BuildContext context) =>
      _Section('Dialogs, menus, toasts, tooltips', [
        _Row('open', [
          ForgeButton(
            label: 'Dialog',
            onPressed: () => showDialog<void>(
              context: context,
              builder: (context) => AlertDialog(
                title: const Text('Move to the trash?'),
                content: const Text(
                  'The file stays on disk until you empty the trash.',
                ),
                actions: [
                  TextButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Cancel'),
                  ),
                  FilledButton(
                    onPressed: () => Navigator.pop(context),
                    child: const Text('Move to trash'),
                  ),
                ],
              ),
            ),
          ),
          ForgeButton(
            label: 'Toast',
            onPressed: () =>
                ScaffoldMessenger.of(context)
                    .showSnackBar(const SnackBar(content: Text('Saved'))),
          ),
          PopupMenuButton<int>(
            tooltip: 'More',
            itemBuilder: (_) => const [
              PopupMenuItem(value: 1, child: Text('Export…')),
              PopupMenuItem(value: 2, child: Text('Change id…')),
              PopupMenuItem(value: 3, child: Text('Move to trash')),
            ],
          ),
          const Tooltip(
            message: 'A tooltip',
            child: Padding(
              padding: EdgeInsets.all(Space.sm),
              child: Text('Hover me'),
            ),
          ),
        ]),
      ]);
}

class _Tables extends StatefulWidget {
  const _Tables();

  @override
  State<_Tables> createState() => _TablesState();
}

class _TablesState extends State<_Tables> {
  bool _ascending = true;
  int? _selected;

  @override
  Widget build(BuildContext context) {
    final rows = [
      ('Captain Bramble', 'Players', 2),
      ('Marta Ironvale', 'Players', 5),
      ('Odo Fennick', 'DM only', 3),
    ]..sort((a, b) => _ascending ? a.$1.compareTo(b.$1) : b.$1.compareTo(a.$1));
    return _Section('Table', [
      DataTable(
        sortColumnIndex: 0,
        sortAscending: _ascending,
        showCheckboxColumn: false,
        columns: [
          DataColumn(
            label: const Text('Name'),
            onSort: (_, ascending) => setState(() => _ascending = ascending),
          ),
          const DataColumn(label: Text('Visibility')),
          const DataColumn(label: Text('Links'), numeric: true),
        ],
        rows: [
          for (var i = 0; i < rows.length; i++)
            DataRow(
              selected: _selected == i,
              onSelectChanged: (_) => setState(() => _selected = i),
              cells: [
                DataCell(Text(rows[i].$1)),
                DataCell(Text(rows[i].$2)),
                DataCell(Text('${rows[i].$3}')),
              ],
            ),
        ],
      ),
    ]);
  }
}
