/// Read-only rendering of a body. Used for the players preview and for field
/// text. Raw HTML stays visible as text.
library;

import 'package:flutter/gestures.dart';
import 'package:material_ui/material_ui.dart';

import '../../domain/format/entity_ref.dart';
import '../../domain/format/markdown/model.dart' as md;
import '../common/campaign_image.dart';
import '../theme/tokens.dart';
import 'view_context.dart';

/// Draws [blocks].
class MarkdownView extends StatefulWidget {
  /// Creates the view.
  const MarkdownView(this.blocks, {required this.view, super.key});

  /// Content, already filtered if players are looking.
  final List<md.Block> blocks;

  /// How links and images are resolved.
  final ViewContext view;

  @override
  State<MarkdownView> createState() => _MarkdownViewState();
}

class _MarkdownViewState extends State<MarkdownView> {
  final List<TapGestureRecognizer> _taps = [];

  void _clearTaps() {
    for (final tap in _taps) {
      tap.dispose();
    }
    _taps.clear();
  }

  @override
  void dispose() {
    _clearTaps();
    super.dispose();
  }

  TapGestureRecognizer _tap(VoidCallback action) {
    final tap = TapGestureRecognizer()..onTap = action;
    _taps.add(tap);
    return tap;
  }

  TextStyle _style(md.Marks marks) {
    final t = ForgeTokens.of(context);
    return TextStyle(
      fontWeight: marks.bold ? FontWeight.bold : null,
      fontStyle: marks.italic ? FontStyle.italic : null,
      fontFamily: marks.code ? 'monospace' : null,
      decoration: TextDecoration.combine([
        if (marks.strike) TextDecoration.lineThrough,
        if (marks.href != null) TextDecoration.underline,
      ]),
      color: marks.href != null ? t.accent : null,
    );
  }

  InlineSpan _span(md.Inline inline) {
    switch (inline) {
      case md.TextRun(:final text, :final marks):
        final href = marks.href;
        return TextSpan(
          text: text,
          style: _style(marks),
          recognizer: href == null
              ? null
              : _tap(() => widget.view.openLink(context, href)),
        );
      case md.WikiLink(:final ref, :final alias, :final marks):
        return _wiki(ref, alias, marks);
      case md.HardBreak():
        return const TextSpan(text: '\n');
    }
  }

  InlineSpan _wiki(EntityRef ref, String? alias, md.Marks marks) {
    final t = ForgeTokens.of(context);
    final name = widget.view.nameOf(ref);
    if (name == null) {
      return TextSpan(
        text: '${alias ?? ref} (missing)',
        style: _style(marks).copyWith(color: t.warning),
      );
    }
    return TextSpan(
      text: alias ?? name,
      style: _style(marks)
          .copyWith(color: t.accent, decoration: TextDecoration.underline),
      recognizer: _tap(() => widget.view.openEntry(ref)),
    );
  }

  Widget _rich(List<md.Inline> inlines, [TextStyle? style]) =>
      Text.rich(TextSpan(style: style, children: inlines.map(_span).toList()));

  Widget _blocks(List<md.Block> blocks) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    mainAxisSize: MainAxisSize.min,
    children: [
      for (final block in blocks)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: _block(block),
        ),
    ],
  );

  Widget _box(Widget child, {Color? color, String? label}) {
    final t = ForgeTokens.of(context);
    return Container(
      padding: const EdgeInsets.only(left: 12, top: 4),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: color ?? t.border, width: 3)),
      ),
      child: label == null
          ? child
          : Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(label, style: Theme.of(context).textTheme.labelMedium),
                child,
              ],
            ),
    );
  }

  Widget _block(md.Block block) {
    final theme = Theme.of(context).textTheme;
    final t = ForgeTokens.of(context);
    switch (block) {
      case md.Paragraph(:final inlines):
        return _rich(inlines);
      case md.Heading(:final level, :final inlines):
        return Semantics(
          header: true,
          child: _rich(inlines, switch (level) {
            1 => theme.headlineSmall,
            2 => theme.titleLarge,
            3 => theme.titleMedium,
            _ => theme.titleSmall,
          }),
        );
      case md.ListBlock(:final items, :final ordered, :final start):
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            for (final (i, item) in items.indexed)
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  SizedBox(
                    width: 28,
                    child: switch (item.checked) {
                      null => Text(ordered ? '${start + i}.' : '•'),
                      final done => Icon(
                        done ? Icons.check_box : Icons.check_box_outline_blank,
                        size: 18,
                        semanticLabel: done ? 'Done' : 'Not done',
                      ),
                    },
                  ),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        _rich(item.inlines),
                        if (item.children.isNotEmpty) _blocks(item.children),
                      ],
                    ),
                  ),
                ],
              ),
          ],
        );
      case md.Quote(:final children):
        return _box(_blocks(children));
      case md.DmBlock(:final children):
        return _box(_blocks(children), color: t.warning, label: 'DM only');
      case md.CodeBlock(:final code):
        return Container(
          color: t.surface2,
          padding: const EdgeInsets.all(8),
          child: Text(code, style: const TextStyle(fontFamily: 'monospace')),
        );
      case md.ImageBlock(:final path, :final alt):
        return SizedBox(
          height: 240,
          child: CampaignImage(
            files: widget.view.files,
            path: path,
            thumbnail: false,
            fit: BoxFit.contain,
            label: alt,
          ),
        );
      case md.Divider():
        return const Divider();
    }
  }

  @override
  Widget build(BuildContext context) {
    _clearTaps();
    return _blocks(widget.blocks);
  }
}
