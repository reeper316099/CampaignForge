/// The Prompt tab: builds the text the user copies into their own AI.
library;

import 'dart:async';

import 'package:material_ui/material_ui.dart';

import '../../domain/prompting/context_pack.dart';
import '../../domain/prompting/prompt_builder.dart';
import '../campaign/campaign_controller.dart';
import '../theme/tokens.dart';
import 'pick_entries.dart';
import 'studio_controller.dart';

/// The prompt form and its live preview.
class PromptTab extends StatefulWidget {
  /// Creates the tab.
  const PromptTab({required this.campaign, super.key});

  /// Campaign state.
  final CampaignController campaign;

  @override
  State<PromptTab> createState() => _PromptTabState();
}

class _PromptTabState extends State<PromptTab> {
  late final TextEditingController _request = TextEditingController(
    text: _studio.request,
  );
  late final TextEditingController _limit = TextEditingController(
    text: '${_studio.warnLimit}',
  );

  StudioController get _studio => widget.campaign.studio;

  @override
  void initState() {
    super.initState();
    if (_studio.prompt.isEmpty) scheduleMicrotask(_studio.rebuild);
  }

  @override
  void dispose() {
    _request.dispose();
    _limit.dispose();
    super.dispose();
  }

  Future<void> _pick({required bool forRevise}) async {
    final c = widget.campaign;
    final picked = await pickEntries(
      context,
      title: forRevise ? 'Entries to revise' : 'Entries to include in full',
      campaign: c,
      initial: forRevise ? _studio.revising : _studio.full,
    );
    if (picked == null) return;
    _studio.edit(() {
      if (forRevise) {
        _studio.revising = picked;
      } else {
        _studio.full = picked;
      }
    });
  }

  Widget _form(BuildContext context) {
    final s = _studio;
    final pack = widget.campaign.repo.pack;
    final tags = widget.campaign.repo.index.tags;
    return ListView(
      padding: const EdgeInsets.all(16),
      children: [
        SegmentedButton<PromptMode>(
          segments: const [
            ButtonSegment(
              value: PromptMode.create,
              icon: Icon(Icons.add_circle_outline),
              label: Text('Create new'),
            ),
            ButtonSegment(
              value: PromptMode.revise,
              icon: Icon(Icons.edit_note),
              label: Text('Revise existing'),
            ),
          ],
          selected: {s.mode},
          onSelectionChanged: (v) => s.edit(() => s.mode = v.first),
        ),
        const SizedBox(height: 12),
        if (pack.presets.isNotEmpty)
          DropdownButtonFormField<String?>(
            key: ValueKey('preset ${s.presetKey}'),
            initialValue: s.presetKey,
            isExpanded: true,
            decoration: const InputDecoration(labelText: 'Preset'),
            items: [
              const DropdownMenuItem(value: null, child: Text('None')),
              for (final p in pack.presets)
                DropdownMenuItem(value: p.key, child: Text(p.label)),
            ],
            onChanged: (v) => s.edit(() => s.presetKey = v),
          ),
        const SizedBox(height: 12),
        TextField(
          controller: _request,
          minLines: 3,
          maxLines: 8,
          decoration: const InputDecoration(
            labelText: 'What do you want?',
            alignLabelWithHint: true,
          ),
          onChanged: (v) => s.edit(() => s.request = v),
        ),
        if (s.mode == PromptMode.revise) ...[
          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              OutlinedButton.icon(
                icon: const Icon(Icons.checklist),
                label: const Text('Choose entries to revise…'),
                onPressed: () => unawaited(_pick(forRevise: true)),
              ),
              Text('${s.revising.length} chosen'),
            ],
          ),
          if (s.revising.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text(
                'Pick at least one entry; its full file is included.',
              ),
            ),
        ],
        const SizedBox(height: 16),
        DropdownButtonFormField<ContextLevel>(
          key: ValueKey('level ${s.level}'),
          initialValue: s.level,
          isExpanded: true,
          decoration: const InputDecoration(labelText: 'Campaign context'),
          items: const [
            DropdownMenuItem(value: ContextLevel.none, child: Text('None')),
            DropdownMenuItem(
              value: ContextLevel.indexOnly,
              child: Text('Index only (names, summaries, tags, links)'),
            ),
            DropdownMenuItem(
              value: ContextLevel.indexAndSelected,
              child: Text('Index plus chosen entries in full'),
            ),
            DropdownMenuItem(
              value: ContextLevel.custom,
              child: Text('Custom: only some types and tags'),
            ),
          ],
          onChanged: (v) => s.edit(() => s.level = v ?? ContextLevel.indexOnly),
        ),
        if (s.level == ContextLevel.indexAndSelected)
          Padding(
            padding: const EdgeInsets.only(top: 8),
            child: Wrap(
              spacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                OutlinedButton.icon(
                  icon: const Icon(Icons.checklist),
                  label: const Text('Choose entries…'),
                  onPressed: () => unawaited(_pick(forRevise: false)),
                ),
                Text('${s.full.length} chosen'),
              ],
            ),
          ),
        if (s.level == ContextLevel.custom) ...[
          const SizedBox(height: 8),
          Text('Types', style: Theme.of(context).textTheme.labelLarge),
          Wrap(
            spacing: 6,
            children: [
              for (final type in pack.types)
                FilterChip(
                  label: Text(type.label),
                  selected: s.types.contains(type.key),
                  onSelected: (on) => s.edit(
                    () => s.types = on
                        ? {...s.types, type.key}
                        : s.types.difference({type.key}),
                  ),
                ),
            ],
          ),
          if (tags.isNotEmpty) ...[
            const SizedBox(height: 8),
            Text('Tags', style: Theme.of(context).textTheme.labelLarge),
            Wrap(
              spacing: 6,
              children: [
                for (final tag in tags)
                  FilterChip(
                    label: Text(tag),
                    selected: s.tags.contains(tag),
                    onSelected: (on) => s.edit(
                      () => s.tags = on
                          ? {...s.tags, tag}
                          : s.tags.difference({tag}),
                    ),
                  ),
              ],
            ),
          ],
        ],
        CheckboxListTile(
          contentPadding: EdgeInsets.zero,
          value: s.excludeDm,
          title: const Text('Leave out DM-only fields and DM blocks'),
          subtitle: const Text(
            'Off by default, because the AI is working for you, the DM. '
            'Turn it on before sharing the prompt with anyone else.',
          ),
          onChanged: (v) => s.edit(() => s.excludeDm = v ?? false),
        ),
        if (s.excludeDm && s.mode == PromptMode.revise)
          const Text(
            'Careful: revised files would come back without their secrets. '
            'Importing such a reply warns you, but check the differences.',
          ),
        const SizedBox(height: 8),
        // A Wrap, so large text sizes move "characters" down instead of
        // running off the edge of the narrow form.
        Wrap(
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 8,
          runSpacing: 4,
          children: [
            const Text('Warn above'),
            SizedBox(
              width: 100,
              child: TextField(
                controller: _limit,
                keyboardType: TextInputType.number,
                decoration: const InputDecoration(isDense: true),
                onSubmitted: _setLimit,
                onTapOutside: (_) => _setLimit(_limit.text),
              ),
            ),
            const Text('characters'),
          ],
        ),
      ],
    );
  }

  void _setLimit(String text) {
    final n = int.tryParse(text.trim());
    if (n != null && n >= 1000 && n <= 10000000) {
      _studio.setWarnLimit(n);
    } else {
      _limit.text = '${_studio.warnLimit}';
    }
  }

  Widget _preview(BuildContext context) {
    final s = _studio;
    final t = ForgeTokens.of(context);
    final text = Theme.of(context).textTheme;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
          child: Wrap(
            spacing: 8,
            runSpacing: 8,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Semantics(
                liveRegion: true,
                child: Text(
                  '${s.prompt.length} characters · about '
                  '${roughTokens(s.prompt)} tokens (rough estimate)',
                  style: text.bodyMedium,
                ),
              ),
              FilledButton.icon(
                icon: const Icon(Icons.copy),
                label: const Text('Copy prompt'),
                onPressed: s.prompt.isEmpty
                    ? null
                    : () => unawaited(s.copyPrompt()),
              ),
              OutlinedButton.icon(
                icon: const Icon(Icons.save_alt),
                label: const Text('Save as .md'),
                onPressed: s.prompt.isEmpty
                    ? null
                    : () => unawaited(s.savePrompt()),
              ),
            ],
          ),
        ),
        if (s.tooLong)
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Row(
              children: [
                Icon(Icons.warning_amber, color: t.warning, size: 18),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    'This is longer than ${s.warnLimit} characters. Some AIs '
                    'cut off long messages; try a smaller context.',
                  ),
                ),
              ],
            ),
          ),
        Expanded(
          child: Container(
            margin: const EdgeInsets.all(16),
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: t.surface,
              border: Border.all(color: t.border),
              borderRadius: BorderRadius.circular(t.radius),
            ),
            child: Scrollbar(
              child: SingleChildScrollView(
                child: SizedBox(
                  width: double.infinity,
                  child: SelectableText(
                    s.prompt,
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 12,
                    ),
                  ),
                ),
              ),
            ),
          ),
        ),
        const Padding(
          padding: EdgeInsets.fromLTRB(16, 0, 16, 12),
          child: Text(
            'There is no send button: Campaign Forge has no AI inside. Paste '
            'this into your own, then bring the reply to the Import tab.',
          ),
        ),
      ],
    );
  }

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: _studio,
    builder: (context, _) => Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        SizedBox(width: 380, child: _form(context)),
        const VerticalDivider(width: 1),
        Expanded(child: _preview(context)),
      ],
    ),
  );
}
