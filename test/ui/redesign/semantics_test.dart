// Redesign safety net: icon-only buttons need a name, and the Tab key must be
// able to reach every enabled icon button on the main screens.
import 'package:campaign_forge/domain/format/entity_ref.dart';
import 'package:campaign_forge/ui/campaign/campaign_controller.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

import '../../support/ui_harness.dart';

/// Enabled [IconButton]s currently on screen.
List<IconButton> _iconButtons(WidgetTester tester) => [
  for (final b in tester.widgetList<IconButton>(find.byType(IconButton)))
    if (b.onPressed != null) b,
];

/// Fails for any enabled icon-only button without a tooltip.
void _expectNamed(WidgetTester tester, String screen) {
  for (final b in _iconButtons(tester)) {
    expect(
      b.tooltip,
      isNotNull,
      reason: '$screen: an icon button has no tooltip/label ($b)',
    );
  }
}

/// Presses Tab until focus has moved through everything, returning the icon
/// buttons that received focus.
Future<Set<IconButton>> _tabThrough(WidgetTester tester) async {
  final reached = <IconButton>{};
  for (var i = 0; i < 80; i++) {
    await tester.sendKeyEvent(LogicalKeyboardKey.tab);
    await tester.pump();
    final ctx = FocusManager.instance.primaryFocus?.context;
    final button = ctx?.findAncestorWidgetOfExactType<IconButton>();
    if (button != null) reached.add(button);
  }
  return reached;
}

void main() {
  testWidgets('icon buttons are named and reachable with Tab', (tester) async {
    final h = await Harness.create(tester, sample: true);
    await h.pump(tester);
    tester.view.physicalSize = const Size(1280, 800);
    _expectNamed(tester, 'dashboard');

    await h.openSample(tester);
    final c = h.app.campaign!;
    for (final (name, section) in <(String, Section)>[
      ('overview', const OverviewSection()),
      ('npc list', const TypeSection('npc')),
      ('studio', const StudioSection()),
      ('review', const ReviewSection()),
      ('trash', const TrashSection()),
    ]) {
      c.go(section);
      await settle(tester);
      _expectNamed(tester, name);
    }
    // ignore: unawaited_futures
    c.openEntry(const EntityRef('npc', 'marta-ironvale'));
    await settle(tester);
    _expectNamed(tester, 'entry page');

    final enabled = _iconButtons(tester).toSet();
    final reached = await _tabThrough(tester);
    final missed = enabled.difference(reached);
    expect(
      missed,
      isEmpty,
      reason:
          'Tab never reached ${missed.length} icon button(s) on the entry '
          'page',
    );
  });
}
