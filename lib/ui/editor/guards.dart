/// Keeps text from crossing the edge of a DM or quote box by accident. Without
/// these, one Backspace could move a secret into text players see.
library;

import 'package:appflowy_editor/appflowy_editor.dart' as af;
import 'package:flutter/widgets.dart' show KeyEventResult;

import 'bridge.dart';

/// The innermost DM or quote box holding [node], or null.
af.Node? containerOf(af.Node? node) {
  var parent = node?.parent;
  while (parent != null && !ForgeBlock.containers.contains(parent.type)) {
    parent = parent.parent;
  }
  return parent;
}

/// A selection trimmed to the box it starts in, or null if it is already fine.
///
/// Typing over, cutting or deleting a selection that crosses a box's edge would
/// merge the two sides, so such a selection is not allowed to exist.
af.Selection? confineSelection(af.EditorState state, af.Selection selection) {
  if (selection.isCollapsed) return null;
  final start = state.getNodeAtPath(selection.start.path);
  final end = state.getNodeAtPath(selection.end.path);
  if (start == null || end == null) return null;
  final home = containerOf(start);
  if (identical(home, containerOf(end))) return null;
  final forward = selection.isForward == false;
  // Walk from the end where the user began until the next step would leave.
  var node = start;
  while (true) {
    final next = forward ? _next(node) : _previous(node);
    if (next == null ||
        !identical(containerOf(next), home) ||
        ForgeBlock.containers.contains(next.type)) {
      break;
    }
    node = next;
  }
  final edge = af.Position(
    path: node.path,
    offset: forward ? node.delta?.length ?? 0 : 0,
  );
  return af.Selection(start: selection.start, end: edge);
}

af.Node? _next(af.Node node) {
  if (node.children.isNotEmpty) return node.children.first;
  af.Node? current = node;
  while (current != null) {
    if (current.next != null) return current.next;
    current = current.parent;
  }
  return null;
}

af.Node? _previous(af.Node node) {
  var current = node.previous;
  if (current == null) {
    final parent = node.parent;
    return parent?.parent == null ? null : parent;
  }
  while (current != null && current.children.isNotEmpty) {
    current = current.children.last;
  }
  return current;
}

af.Node? _cursorNode(af.EditorState state) {
  final selection = state.selection;
  return selection == null || !selection.isCollapsed
      ? null
      : state.getNodeAtPath(selection.start.path);
}

/// Backspace at the very start of a box would pull its first line out.
final af.CommandShortcutEvent keepBoxStart = af.CommandShortcutEvent(
  key: 'forge: keep the first line inside its box',
  command: 'backspace',
  getDescription: null,
  handler: (state) {
    final node = _cursorNode(state);
    final box = containerOf(node);
    if (node == null || box == null || state.selection?.start.offset != 0) {
      return KeyEventResult.ignored;
    }
    final first = identical(node.parent, box) && node.previous == null;
    if (!first) return KeyEventResult.ignored;
    // An empty box can be removed this way; there is nothing to leak.
    if (box.children.length == 1 && (node.delta?.isEmpty ?? true)) {
      final transaction = state.transaction
        ..insertNode(box.path, af.paragraphNode())
        ..deleteNode(box)
        ..afterSelection = af.Selection.collapsed(af.Position(path: box.path));
      state.apply(transaction);
    }
    return KeyEventResult.handled;
  },
);

/// Shift+Tab must not outdent a line out of its box.
final af.CommandShortcutEvent keepBoxOutdent = af.CommandShortcutEvent(
  key: 'forge: no outdent out of a box',
  command: 'shift+tab',
  getDescription: null,
  handler: (state) {
    final node = state.selection == null
        ? null
        : state.getNodeAtPath(state.selection!.start.path);
    return node?.parent != null &&
            ForgeBlock.containers.contains(node?.parent?.type)
        ? KeyEventResult.handled
        : KeyEventResult.ignored;
  },
);

/// Down arrow at the end of a box moves to what follows it.
final af.CommandShortcutEvent leaveBoxDown = af.CommandShortcutEvent(
  key: 'forge: arrow down out of a box',
  command: 'arrow down',
  getDescription: null,
  handler: (state) {
    final node = _cursorNode(state);
    final box = containerOf(node);
    if (node == null ||
        box == null ||
        !identical(node.parent, box) ||
        node.next != null ||
        state.selection?.start.offset != (node.delta?.length ?? 0)) {
      return KeyEventResult.ignored;
    }
    final after = box.next;
    if (after == null || after.delta == null) {
      return KeyEventResult.ignored;
    }
    state.selection = af.Selection.collapsed(af.Position(path: after.path));
    return KeyEventResult.handled;
  },
);

/// Enter inside code adds a line to the same block.
final af.CharacterShortcutEvent newLineInCode = af.CharacterShortcutEvent(
  key: 'forge: new line in code',
  character: '\n',
  handler: (state) async {
    final node = _cursorNode(state);
    if (node?.type != ForgeBlock.code) return false;
    await state.insertTextAtCurrentSelection('\n');
    return true;
  },
);

/// Enter on an empty last line of a box leaves the box.
final af.CharacterShortcutEvent leaveBoxOnEmptyLine = af.CharacterShortcutEvent(
  key: 'forge: enter on an empty line leaves the box',
  character: '\n',
  handler: (state) async {
    final node = _cursorNode(state);
    final box = containerOf(node);
    if (node == null ||
        box == null ||
        !identical(node.parent, box) ||
        node.type != af.ParagraphBlockKeys.type ||
        node.next != null ||
        box.children.length < 2 ||
        !(node.delta?.isEmpty ?? true)) {
      return false;
    }
    final after = box.path.next;
    final transaction = state.transaction
      ..insertNode(after, af.paragraphNode())
      ..deleteNode(node)
      ..afterSelection = af.Selection.collapsed(af.Position(path: after));
    await state.apply(transaction);
    return true;
  },
);

/// Wraps a typing shortcut so Markdown shortcuts leave code alone.
af.CharacterShortcutEvent outsideCode(af.CharacterShortcutEvent event) =>
    af.CharacterShortcutEvent(
      key: event.key,
      character: event.character,
      handler: (state) async {
        final selection = state.selection;
        if (selection != null &&
            state.getNodeAtPath(selection.start.path)?.type ==
                ForgeBlock.code) {
          return false;
        }
        return event.handler(state);
      },
    );
