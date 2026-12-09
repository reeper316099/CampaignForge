/// The rich text editor for an entry's body.
library;

import 'dart:async';

import 'package:appflowy_editor/appflowy_editor.dart' as af;
// The editor is built on the older material library; its menus and toolbar
// look these up.
// ignore: deprecated_member_use
import 'package:flutter/material.dart' as fm;
import 'package:material_ui/material_ui.dart';

import '../../data/campaign_files.dart';
import '../../domain/format/entity_ref.dart';
import '../common/campaign_image.dart';
import '../entity/entity_draft.dart';
import '../theme/tokens.dart';
import 'bridge.dart';
import 'entry_picker.dart';
import 'guards.dart';

/// What the editor needs from the page around it.
class EditorHooks {
  /// Creates the hooks.
  const EditorHooks({
    required this.files,
    required this.choices,
    required this.nameOf,
    required this.openEntry,
    required this.openLink,
    required this.addImage,
  });

  /// The campaign folder.
  final CampaignFiles files;

  /// Entries that can be linked to.
  final List<EntryChoice> Function() choices;

  /// An entry's name, or null if it doesn't exist.
  final String? Function(EntityRef ref) nameOf;

  /// Goes to an entry.
  final void Function(EntityRef ref) openEntry;

  /// Asks to open a web link.
  final void Function(String href) openLink;

  /// Lets the user add a picture; returns its path and description.
  final Future<({String path, String alt})?> Function() addImage;
}

/// Editor for [draft]'s body. Give it a new key when the draft is reloaded.
class BodyEditor extends StatefulWidget {
  /// Creates the editor.
  const BodyEditor({required this.draft, required this.hooks, super.key});

  /// What is being edited.
  final EntityDraft draft;

  /// The surroundings.
  final EditorHooks hooks;

  @override
  State<BodyEditor> createState() => BodyEditorState();
}

/// Public so tests can drive the editor.
class BodyEditorState extends State<BodyEditor> {
  /// The editor's own state.
  late final af.EditorState editor = af.EditorState(
    document: documentFromBlocks(
      widget.draft.markdown.blocks,
      (ref) => widget.hooks.nameOf(ref) ?? ref.slug.replaceAll('-', ' '),
    ),
  )..editable = !widget.draft.bodyReadOnly;

  late final af.EditorScrollController _scroll = af.EditorScrollController(
    editorState: editor,
  );
  late final StreamSubscription<Object?> _changes;
  final FocusNode _focus = FocusNode(debugLabel: 'body editor');

  @override
  void initState() {
    super.initState();
    // Typing next to a link or a line wrap must not copy its hidden marks.
    af.appflowyEditorSliceAttributes = _sliceAttributes;
    // The editor opens links itself unless told otherwise.
    af.editorLaunchUrl = (href) async {
      if (href != null && mounted) widget.hooks.openLink(href);
      return true;
    };
    widget.draft.bodySource = () => blocksFromDocument(editor.document);
    _changes = editor.transactionStream.listen((event) {
      final (time, transaction, _) = event;
      if (time == af.TransactionTime.after &&
          transaction.operations.isNotEmpty) {
        widget.draft.touchBody();
      }
    });
    editor.selectionNotifier.addListener(_confine);
  }

  static af.Attributes? _sliceAttributes(af.Delta delta, int index) {
    final base = af.defaultAppFlowyEditorSliceAttributes?.call(delta, index);
    if (base == null) return null;
    Object? linkAt(int at) {
      var start = 0;
      for (final op in delta.whereType<af.TextInsert>()) {
        if (at >= start && at < start + op.length) {
          return op.attributes?[ForgeText.wikiId];
        }
        start += op.length;
      }
      return null;
    }

    // Inside a link, new letters join it; at either edge they don't.
    final before = linkAt(index - 1);
    if (before != null && before == linkAt(index)) return base;
    return {
      for (final entry in base.entries)
        if (!ForgeText.all.contains(entry.key)) entry.key: entry.value,
    };
  }

  void _confine() {
    final selection = editor.selection;
    if (selection == null) return;
    final confined = confineSelection(editor, selection);
    if (confined != null && confined != selection) editor.selection = confined;
  }

  @override
  void dispose() {
    // Keep the final content readable for a save that is still pending.
    final blocks = blocksFromDocument(editor.document);
    widget.draft.bodySource = () => blocks;
    editor.selectionNotifier.removeListener(_confine);
    unawaited(_changes.cancel());
    _focus.dispose();
    _scroll.dispose();
    editor.dispose();
    super.dispose();
  }

  /// Asks for an entry and writes a link to it at the cursor.
  Future<void> insertLink() async {
    final selection = editor.selection;
    final choice = await pickEntry(context, widget.hooks.choices());
    if (choice == null || selection == null || !mounted) return;
    final node = editor.getNodeAtPath(selection.start.path);
    if (node?.delta == null || node == null) return;
    final offset = selection.start.offset;
    final transaction = editor.transaction
      ..insertText(
        node,
        offset,
        choice.name,
        attributes: wikiAttributes(choice.ref, choice.name),
      )
      ..afterSelection = af.Selection.collapsed(
        af.Position(path: node.path, offset: offset + choice.name.length),
      );
    await editor.apply(transaction);
  }

  /// Typing `[[` opens the link list.
  Future<bool> _secondBracket(af.EditorState state) async {
    final selection = state.selection;
    if (selection == null || !selection.isCollapsed) return false;
    final node = state.getNodeAtPath(selection.start.path);
    final offset = selection.start.offset;
    final text = node?.delta?.toPlainText() ?? '';
    if (node == null || offset == 0 || text[offset - 1] != '[') return false;
    final transaction = state.transaction
      ..deleteText(node, offset - 1, 1)
      ..afterSelection = af.Selection.collapsed(
        af.Position(path: node.path, offset: offset - 1),
      );
    await state.apply(transaction);
    unawaited(insertLink());
    return true;
  }

  /// Puts [node] after the current block and moves the cursor into it.
  Future<void> insertBlock(af.Node node) async {
    final selection = editor.selection;
    final current = selection == null
        ? editor.document.root.children.lastOrNull
        : editor.getNodeAtPath(selection.end.path);
    if (current == null) return;
    final empty =
        current.type == af.ParagraphBlockKeys.type &&
        (current.delta?.isEmpty ?? false);
    final path = empty ? current.path : current.path.next;
    final inner = node.delta != null
        ? path
        : ForgeBlock.containers.contains(node.type)
        ? [...path, 0]
        : path.next;
    // A block with no text needs a line after it to keep typing on.
    final bare =
        node.delta == null && !ForgeBlock.containers.contains(node.type);
    final transaction = editor.transaction
      ..insertNodes(path, [node, if (bare) af.paragraphNode()]);
    if (empty) transaction.deleteNode(current);
    transaction.afterSelection = af.Selection.collapsed(
      af.Position(path: inner),
    );
    await editor.apply(transaction);
  }

  Future<void> _insertImage() async {
    final image = await widget.hooks.addImage();
    if (image == null || !mounted) return;
    await insertBlock(
      af.Node(
        type: ForgeBlock.image,
        attributes: {'path': image.path, 'alt': image.alt},
      ),
    );
  }

  List<af.SelectionMenuItem> _menu() {
    af.SelectionMenuItem item(
      String name,
      IconData icon,
      List<String> keywords,
      Future<void> Function() run,
    ) => af.SelectionMenuItem(
      getName: () => name,
      icon: (_, selected, _) => Icon(icon, size: 18),
      keywords: keywords,
      // Not awaited: the menu must close before any dialog opens.
      handler: (_, _, _) async => unawaited(run()),
    );

    Future<void> block(af.Node node) => insertBlock(node);
    return [
      item('Text', Icons.notes, ['text'], () => block(af.paragraphNode())),
      for (var level = 1; level <= 3; level++)
        item('Heading $level', Icons.title, [
          'heading $level',
          'h$level',
        ], () => block(af.headingNode(level: level))),
      item('Bulleted list', Icons.format_list_bulleted, [
        'bulleted',
        'list',
      ], () => block(af.bulletedListNode())),
      item('Numbered list', Icons.format_list_numbered, [
        'numbered',
        'list',
      ], () => block(af.numberedListNode())),
      item('Checkbox', Icons.check_box_outlined, [
        'todo',
        'checkbox',
      ], () => block(af.todoListNode(checked: false))),
      item('Quote', Icons.format_quote, ['quote'], () => block(af.quoteNode())),
      item(
        'DM only block',
        Icons.lock_outline,
        ['dm', 'secret'],
        () =>
            block(af.Node(type: ForgeBlock.dm, children: [af.paragraphNode()])),
      ),
      item(
        'Code',
        Icons.code,
        ['code'],
        () => block(
          af.Node(
            type: ForgeBlock.code,
            attributes: {'delta': af.Delta().toJson(), 'language': ''},
          ),
        ),
      ),
      item('Divider', Icons.horizontal_rule, [
        'divider',
        'rule',
      ], () => block(af.dividerNode())),
      item('Link to entry', Icons.link, ['link'], insertLink),
      item('Image', Icons.image_outlined, ['image', 'picture'], _insertImage),
    ];
  }

  InlineSpan _decorate(
    BuildContext context,
    af.Node node,
    int index,
    af.TextInsert text,
    TextSpan before,
    TextSpan after,
  ) {
    final ref = EntityRef.tryParse('${text.attributes?[ForgeText.wiki] ?? ''}');
    if (ref == null) {
      return af.defaultTextSpanDecoratorForAttribute(
        context,
        node,
        index,
        text,
        before,
        after,
      );
    }
    final t = ForgeTokens.of(this.context);
    final exists = widget.hooks.nameOf(ref) != null;
    return TextSpan(
      text: text.text,
      mouseCursor: SystemMouseCursors.click,
      semanticsLabel: exists ? null : '${text.text}, missing entry',
      style: (before.style ?? const TextStyle()).copyWith(
        color: exists ? t.accent : t.warning,
        decoration: TextDecoration.underline,
        // A wavy line marks a missing target without relying on color.
        decorationStyle: exists ? null : TextDecorationStyle.wavy,
      ),
    );
  }

  /// Opens the link the cursor is in (Cmd/Ctrl+Enter).
  bool openLinkAtCursor() {
    final selection = editor.selection;
    if (selection == null) return false;
    final delta = editor.getNodeAtPath(selection.start.path)?.delta;
    var start = 0;
    for (final op in delta?.whereType<af.TextInsert>() ?? <af.TextInsert>[]) {
      final end = start + op.length;
      if (selection.start.offset >= start && selection.start.offset <= end) {
        final ref = EntityRef.tryParse(
          '${op.attributes?[ForgeText.wiki] ?? ''}',
        );
        if (ref != null && widget.hooks.nameOf(ref) != null) {
          widget.hooks.openEntry(ref);
          return true;
        }
      }
      start = end;
    }
    return false;
  }

  Map<String, af.BlockComponentBuilder> _builders(ForgeTokens t) {
    final standard = af.standardBlockComponentBuilderMap;
    final unsupported = _NoteBuilder(
      'This kind of content is not supported and is saved as plain text.',
    );
    return {
      for (final entry in standard.entries) entry.key: entry.value,
      // The stock quote bar has a fixed color; use the theme's.
      af.QuoteBlockKeys.type: af.QuoteBlockComponentBuilder(
        // The standard map always has a quote builder.
        configuration: standard[af.QuoteBlockKeys.type]!.configuration,
        iconBuilder: (_, _) => Padding(
          padding: const EdgeInsets.only(right: 8),
          child: ColoredBox(color: t.border, child: const SizedBox(width: 4)),
        ),
      ),
      // The editor's own image block would fetch from the internet.
      af.ImageBlockKeys.type: _NoteBuilder('Remote images are not allowed.'),
      af.TableBlockKeys.type: unsupported,
      ForgeBlock.dm: _BoxBuilder(editor, t.warning, 'DM only'),
      ForgeBlock.quote: _BoxBuilder(editor, t.border, 'Quote'),
      ForgeBlock.code: af.ParagraphBlockComponentBuilder(
        configuration: af.BlockComponentConfiguration(
          textStyle: (_, {textSpan}) =>
              const TextStyle(fontFamily: 'monospace'),
          placeholderText: (_) => 'Code',
        ),
      ),
      ForgeBlock.image: _ImageBuilder(editor, widget.hooks.files),
    };
  }

  @override
  Widget build(BuildContext context) {
    final t = ForgeTokens.of(context);
    final theme = Theme.of(context);
    final base = theme.textTheme.bodyLarge ?? const TextStyle(fontSize: 16);
    final dropped = {
      af.toggleHighlightCommand,
      af.openLinksCommand,
      af.openInlineLinkCommand,
    };
    final editorWidget = af.AppFlowyEditor(
      editorState: editor,
      editorScrollController: _scroll,
      focusNode: _focus,
      editable: !widget.draft.bodyReadOnly,
      blockComponentBuilders: _builders(t),
      blockWrapper: (context, {required node, required child}) =>
          node.type == ForgeBlock.code
          ? ColoredBox(color: t.surface2, child: child)
          : child,
      characterShortcutEvents: [
        newLineInCode,
        leaveBoxOnEmptyLine,
        af.CharacterShortcutEvent(
          key: 'forge: link picker',
          character: '[',
          handler: _secondBracket,
        ),
        outsideCode(
          af.customSlashCommand(
            _menu(),
            style: theme.brightness == Brightness.dark
                ? af.SelectionMenuStyle.dark
                : af.SelectionMenuStyle.light,
          ),
        ),
        for (final event in af.standardCharacterShortcutEvents)
          if (event != af.slashCommand) outsideCode(event),
      ],
      commandShortcutEvents: [
        keepBoxStart,
        keepBoxOutdent,
        leaveBoxDown,
        af.CommandShortcutEvent(
          key: 'forge: open the link at the cursor',
          command: 'ctrl+enter',
          macOSCommand: 'cmd+enter',
          getDescription: null,
          handler: (_) => openLinkAtCursor()
              ? KeyEventResult.handled
              : KeyEventResult.ignored,
        ),
        for (final event in af.standardCommandShortcutEvents)
          // Underline has no Markdown form.
          if (!dropped.contains(event) && !event.key.contains('underline'))
            event,
      ],
      editorStyle: af.EditorStyle.desktop(
        padding: const EdgeInsets.symmetric(horizontal: 20),
        cursorColor: t.accent,
        selectionColor: t.accent.withValues(alpha: 0.3),
        textStyleConfiguration: af.TextStyleConfiguration(
          text: base.copyWith(color: t.text),
          href: TextStyle(
            color: t.accent,
            decoration: TextDecoration.underline,
          ),
          code: TextStyle(fontFamily: 'monospace', backgroundColor: t.surface2),
        ),
        textScaleFactor: MediaQuery.textScalerOf(context).scale(1),
        textSpanDecorator: _decorate,
      ),
    );
    final toolbarred = widget.draft.bodyReadOnly
        ? editorWidget
        : af.FloatingToolbar(
            items: [
              af.paragraphItem,
              ...af.headingItems,
              for (final item in af.markdownFormatItems)
                if (!item.id.contains('underline')) item,
              af.quoteItem,
              af.bulletedListItem,
              af.numberedListItem,
              af.linkItem,
            ],
            editorState: editor,
            editorScrollController: _scroll,
            textDirection: Directionality.of(context),
            child: editorWidget,
          );
    return Localizations.override(
      context: context,
      delegates: const [fm.DefaultMaterialLocalizations.delegate],
      child: fm.Theme(
        data: fm.ThemeData(brightness: theme.brightness),
        child: fm.Material(
          type: fm.MaterialType.transparency,
          child: Semantics(label: 'Body', child: toolbarred),
        ),
      ),
    );
  }
}

/// A box that holds other blocks, such as the DM-only one.
class _BoxBuilder extends af.BlockComponentBuilder {
  _BoxBuilder(this.editor, this.color, this.label);

  final af.EditorState editor;
  final Color color;
  final String label;

  @override
  af.BlockComponentWidget build(af.BlockComponentContext context) => _Block(
    key: context.node.key,
    node: context.node,
    configuration: configuration,
    builder: (buildContext, node) => Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      padding: const EdgeInsets.fromLTRB(12, 4, 4, 4),
      decoration: BoxDecoration(
        border: Border(left: BorderSide(color: color, width: 4)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        mainAxisSize: MainAxisSize.min,
        children: [
          Row(
            children: [
              if (node.type == ForgeBlock.dm)
                const Padding(
                  padding: EdgeInsets.only(right: 4),
                  child: Icon(Icons.lock_outline, size: 14),
                ),
              Text(label, style: Theme.of(buildContext).textTheme.labelMedium),
            ],
          ),
          ...editor.renderer.buildList(buildContext, node.children),
        ],
      ),
    ),
  );

  @override
  af.BlockComponentValidate get validate =>
      (node) => node.delta == null;
}

class _ImageBuilder extends af.BlockComponentBuilder {
  _ImageBuilder(this.editor, this.files);

  final af.EditorState editor;
  final CampaignFiles files;

  @override
  af.BlockComponentWidget build(af.BlockComponentContext context) => _Block(
    key: context.node.key,
    node: context.node,
    configuration: configuration,
    builder: (buildContext, node) => Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Stack(
        alignment: Alignment.topRight,
        children: [
          SizedBox(
            height: 240,
            width: double.infinity,
            child: CampaignImage(
              files: files,
              path: '${node.attributes['path']}',
              thumbnail: false,
              fit: BoxFit.contain,
              label: '${node.attributes['alt'] ?? ''}',
            ),
          ),
          if (editor.editable)
            IconButton.filledTonal(
              tooltip: 'Remove image from the text',
              icon: const Icon(Icons.close),
              onPressed: () =>
                  unawaited(editor.apply(editor.transaction..deleteNode(node))),
            ),
        ],
      ),
    ),
  );

  @override
  af.BlockComponentValidate get validate =>
      (node) => node.delta == null;
}

class _NoteBuilder extends af.BlockComponentBuilder {
  _NoteBuilder(this.message);

  final String message;

  @override
  af.BlockComponentWidget build(af.BlockComponentContext context) => _Block(
    key: context.node.key,
    node: context.node,
    configuration: configuration,
    builder: (_, _) =>
        Padding(padding: const EdgeInsets.all(8), child: Text(message)),
  );
}

/// The smallest possible block widget.
class _Block extends af.BlockComponentStatelessWidget {
  const _Block({
    required super.node,
    required super.configuration,
    required this.builder,
    super.key,
  });

  final Widget Function(BuildContext context, af.Node node) builder;

  @override
  Widget build(BuildContext context) => builder(context, node);
}
