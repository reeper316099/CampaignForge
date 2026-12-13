/// The campaign summary: brief, counts, recent work and anything to fix.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../domain/campaign/campaign_model.dart';
import '../../domain/campaign/entity_model.dart';
import '../../domain/campaign/listing.dart';
import '../../domain/format/entity_ref.dart';
import '../entity/type_icons.dart';
import '../export/export_flow.dart';
import '../kit/page_header.dart';
import '../theme/scale.dart';
import '../theme/tokens.dart';
import 'campaign_controller.dart';

/// A titled box.
class _Panel extends StatelessWidget {
  const _Panel({required this.title, required this.children, this.action});

  final String title;
  final List<Widget> children;
  final Widget? action;

  @override
  Widget build(BuildContext context) {
    final t = ForgeTokens.of(context);
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: t.surface,
        borderRadius: BorderRadius.circular(t.radius),
        border: Border.all(color: t.border),
      ),
      child: Material(
        type: MaterialType.transparency,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                Expanded(
                  child: Semantics(
                    header: true,
                    child: Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                ),
                ?action,
              ],
            ),
            const SizedBox(height: 8),
            ...children,
          ],
        ),
      ),
    );
  }
}

/// The Overview section.
class OverviewPage extends StatelessWidget {
  /// Creates the page.
  const OverviewPage({required this.campaign, super.key});

  /// State.
  final CampaignController campaign;

  @override
  Widget build(BuildContext context) {
    final c = campaign;
    final info = c.repo.info;
    final counts = c.counts;
    final recent = listEntries(
      c.repo.index,
      originOf: c.repo.originOf,
      createdOf: c.createdOf,
      sort: EntitySort.updated,
      playersView: c.playersView,
    ).take(8).toList();
    return ListView(
      padding: const EdgeInsets.all(Space.x3),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: Space.lg),
          child: PageHeader(
            title: info.title,
            description: info.description.isEmpty ? null : info.description,
          ),
        ),
        if (!c.playersView)
          Padding(
            padding: const EdgeInsets.only(bottom: 16),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.image_outlined),
                  label: Text(
                    info.cover == null
                        ? 'Choose cover image…'
                        : 'Change cover image…',
                  ),
                  onPressed: () => unawaited(c.chooseCover()),
                ),
                OutlinedButton.icon(
                  icon: const Icon(Icons.ios_share),
                  label: const Text('Export…'),
                  onPressed: c.exporting
                      ? null
                      : () => unawaited(startExport(context, c)),
                ),
              ],
            ),
          ),
        _Panel(
          title: 'In this campaign',
          children: [
            if (counts.isEmpty)
              const Text('Nothing yet. Pick a type on the left to add one.')
            else
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final type in c.repo.pack.types)
                    if (counts[type.key] case final n?)
                      ActionChip(
                        avatar: Icon(typeIcon(type.icon), size: 18),
                        label: Text('${type.label}: $n'),
                        onPressed: () => c.go(TypeSection(type.key)),
                      ),
                ],
              ),
          ],
        ),
        if (recent.isNotEmpty)
          _Panel(
            title: 'Recently changed',
            children: [for (final e in recent) _link(context, e)],
          ),
        // Everything below is preparation that players must not see.
        if (!c.playersView) ...[
          _BriefPanel(campaign: c),
          _ProblemsPanel(campaign: c),
        ],
      ],
    );
  }

  Widget _link(BuildContext context, EntityEntry entry) => ListTile(
    dense: true,
    leading: Icon(typeIcon(campaign.repo.pack.type(entry.ref.type)?.icon)),
    title: Text(entry.name),
    subtitle: Text(entry.summary, maxLines: 1, overflow: TextOverflow.ellipsis),
    onTap: () => unawaited(campaign.openEntry(entry.ref)),
  );
}

/// The editable campaign brief.
class _BriefPanel extends StatefulWidget {
  const _BriefPanel({required this.campaign});

  final CampaignController campaign;

  @override
  State<_BriefPanel> createState() => _BriefPanelState();
}

class _BriefPanelState extends State<_BriefPanel> {
  final Map<String, TextEditingController> _fields = {};
  bool _editing = false;

  static const _labels = {
    'setting': 'Setting',
    'tone': 'Tone',
    'size': 'Party size',
    'level': 'Party level',
    'themes': 'Themes (comma separated)',
    'avoid': 'Avoid (comma separated)',
    'house': 'House rules',
  };

  Map<String, String> _values(CampaignBrief brief) => {
    'setting': brief.setting,
    'tone': brief.tone,
    'size': '${brief.partySize ?? ''}',
    'level': '${brief.partyLevel ?? ''}',
    'themes': brief.themes.join(', '),
    'avoid': brief.avoid.join(', '),
    'house': brief.houseRules,
  };

  @override
  void dispose() {
    for (final field in _fields.values) {
      field.dispose();
    }
    super.dispose();
  }

  void _edit() {
    final values = _values(widget.campaign.repo.info.brief);
    for (final key in _labels.keys) {
      (_fields[key] ??= TextEditingController()).text = values[key] ?? '';
    }
    setState(() => _editing = true);
  }

  Future<void> _save() async {
    String text(String key) => _fields[key]?.text.trim() ?? '';
    List<String> list(String key) => [
      for (final part in text(key).split(','))
        if (part.trim().isNotEmpty) part.trim(),
    ];
    final info = widget.campaign.repo.info;
    final saved = await widget.campaign.saveInfo(
      info.copyWith(
        brief: CampaignBrief(
          setting: text('setting'),
          tone: text('tone'),
          partySize: int.tryParse(text('size')),
          partyLevel: int.tryParse(text('level')),
          themes: list('themes'),
          avoid: list('avoid'),
          houseRules: text('house'),
        ),
      ),
    );
    if (saved && mounted) setState(() => _editing = false);
  }

  @override
  Widget build(BuildContext context) {
    final values = _values(widget.campaign.repo.info.brief);
    final filled = values.entries.where((e) => e.value.isNotEmpty).toList();
    return _Panel(
      title: 'Campaign brief',
      action: _editing
          ? Wrap(
              spacing: 8,
              children: [
                TextButton(
                  onPressed: () => setState(() => _editing = false),
                  child: const Text('Cancel'),
                ),
                FilledButton(
                  onPressed: () => unawaited(_save()),
                  child: const Text('Save brief'),
                ),
              ],
            )
          : TextButton.icon(
              icon: const Icon(Icons.edit_outlined),
              label: const Text('Edit brief'),
              onPressed: _edit,
            ),
      children: [
        if (_editing)
          for (final MapEntry(:key, value: label) in _labels.entries)
            Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: TextField(
                controller: _fields[key],
                decoration: InputDecoration(labelText: label),
                minLines: 1,
                maxLines: key == 'house' || key == 'setting' ? 4 : 1,
              ),
            )
        else if (filled.isEmpty)
          const Text('Notes about your setting, party and tone go here.')
        else
          for (final e in filled)
            Text('${_labels[e.key]?.split(' (').first}: ${e.value}'),
      ],
    );
  }
}

/// Missing links, unreadable files and the full check.
class _ProblemsPanel extends StatefulWidget {
  const _ProblemsPanel({required this.campaign});

  final CampaignController campaign;

  @override
  State<_ProblemsPanel> createState() => _ProblemsPanelState();
}

class _ProblemsPanelState extends State<_ProblemsPanel> {
  bool _checked = false;

  Future<void> _check() async {
    await widget.campaign.rescan();
    if (mounted) setState(() => _checked = true);
  }

  @override
  Widget build(BuildContext context) {
    final c = widget.campaign;
    final index = c.repo.index;
    final missing = index.missingLinks;
    final broken = index.broken.toList();
    final flawed = [
      for (final e in index.entries)
        if (e.errorCount > 0 || (_checked && e.warningCount > 0)) e,
    ]..sort((a, b) => a.name.compareTo(b.name));
    String name(EntityRef ref) => index[ref]?.name ?? '$ref';
    Widget row(IconData icon, String text) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(
        children: [
          Icon(icon, size: 18),
          const SizedBox(width: 8),
          Expanded(child: Text(text)),
        ],
      ),
    );
    final clean = missing.isEmpty && broken.isEmpty && flawed.isEmpty;
    return _Panel(
      title: 'Things to check',
      action: TextButton.icon(
        icon: const Icon(Icons.fact_check_outlined),
        label: const Text('Check campaign'),
        onPressed: () => unawaited(_check()),
      ),
      children: [
        if (clean)
          Text(
            _checked
                ? 'Checked: no problems found in the files.'
                : 'No broken links or unreadable files.',
          ),
        for (final link in missing.take(50))
          row(
            Icons.link_off,
            '${name(link.from)} links to ${link.to}, which does not exist',
          ),
        if (missing.length > 50)
          Text('…and ${missing.length - 50} more missing links'),
        for (final file in broken.take(50))
          row(
            Icons.error_outline,
            '${file.path} could not be read: '
            '${file.issues.map((i) => i.message).join('; ')}',
          ),
        for (final e in flawed.take(50))
          row(
            Icons.warning_amber,
            '${e.name}: ${e.errorCount} error(s), '
            '${e.warningCount} warning(s) in ${e.path}',
          ),
      ],
    );
  }
}
