import 'dart:io';

import 'package:campaign_forge/domain/format/entity_ref.dart';
import 'package:campaign_forge/domain/maps/pins.dart';
import 'package:campaign_forge/ui/maps/pin_layer.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:material_ui/material_ui.dart';
import 'package:path/path.dart' as p;

import '../support/ui_harness.dart';

const _map = EntityRef('map', 'docks');
const _path = 'entities/maps/docks.md';

String _file(String pins) =>
    '---\nforge: 1\ntype: "map"\nid: "docks"\nname: "Docks"\n'
    'visibility: "players"\nimage: "assets/maps/docks.png"\n$pins---\nA sketch.\n';

Future<Harness> _open(WidgetTester tester, {String pins = ''}) async {
  final h = await Harness.create(tester, sample: true);
  File(p.join(h.samplePath, 'assets/maps/docks.png'))
    ..parent.createSync(recursive: true)
    ..writeAsBytesSync(img.encodePng(img.Image(width: 800, height: 400)));
  File(p.join(h.samplePath, _path))
    ..parent.createSync(recursive: true)
    ..writeAsStringSync(_file(pins));
  await h.pump(tester);
  tester.view.physicalSize = const Size(1800, 1100);
  tester.view.devicePixelRatio = 1;
  addTearDown(tester.view.reset);
  await h.openSample(tester);
  // ignore: unawaited_futures
  h.app.campaign!.openEntry(_map);
  await settle(tester);
  // The picture is decoded asynchronously.
  for (var i = 0; i < 30 && find.byType(PinLayer).evaluate().isEmpty; i++) {
    await tester.runAsync(
      () => Future<void>.delayed(const Duration(milliseconds: 50)),
    );
    await tester.pump();
  }
  await tester.pump();
  return h;
}

Future<void> _tap(WidgetTester tester, Finder finder) async {
  await tester.ensureVisible(finder);
  await tester.pump();
  await tester.tap(finder);
  await settle(tester);
}

List<MapPin> _saved(Harness h) {
  final text = File(p.join(h.samplePath, _path)).readAsStringSync();
  final block = text.split('---')[1];
  final pins = <MapPin>[];
  for (final m in RegExp(r'\{[^}]*\}').allMatches(block)) {
    final map = <String, Object?>{};
    for (final kv in RegExp(r'(\w+): ("[^"]*"|[\d.]+)').allMatches(m[0]!)) {
      final v = kv[2]!;
      map[kv[1]!] = v.startsWith('"')
          ? v.substring(1, v.length - 1)
          : double.parse(v);
    }
    final pin = MapPin.fromData(map);
    if (pin != null) pins.add(pin);
  }
  return pins;
}

/// Lets a dialog finish opening.
Future<void> _dialog(WidgetTester tester) async {
  await settle(tester);
  await tester.pump(const Duration(milliseconds: 400));
}

Rect _picture(WidgetTester tester) => tester.getRect(
  // The Image widget's own rectangle: not clipped like a semantics node.
  find.byWidgetPredicate((w) => w is Image && w.semanticLabel == 'Map picture'),
);

void main() {
  testWidgets('clicking adds a pin at the clicked place, at any zoom', (
    tester,
  ) async {
    final h = await _open(tester);
    await _tap(tester, find.text('Edit pins'));
    var expected = 0;
    // Each click is a little to the side of the last, so it never lands on an
    // earlier pin; the zoom grows by one step each time.
    final clicks = [(0.5, 0.5), (0.58, 0.5), (0.42, 0.5)];
    for (final (n, (fx, fy)) in clicks.indexed) {
      if (n > 0) {
        await _tap(tester, find.byTooltip('Zoom in'));
        await tester.pump(const Duration(milliseconds: 50));
      }
      final rect = _picture(tester);
      await tester.tapAt(
        Offset(rect.left + rect.width * fx, rect.top + rect.height * fy),
      );
      await _dialog(tester);
      await tester.enterText(
        find
            .descendant(
              of: find.byType(AlertDialog),
              matching: find.byType(TextField),
            )
            .first,
        'P$n',
      );
      await tester.pump();
      await _tap(tester, find.text('Save pin'));
      await tester.pump(const Duration(seconds: 2));
      await settle(tester);
      expected++;
      final pins = _saved(h);
      expect(pins, hasLength(expected), reason: 'zoom step $n');
      expect(pins.last.label, 'P$n');
      expect(pins.last.x, closeTo(fx, 0.02), reason: 'zoom step $n');
      expect(pins.last.y, closeTo(fy, 0.02), reason: 'zoom step $n');
    }
  });

  testWidgets('pins keep their size and stay on their spot when zooming', (
    tester,
  ) async {
    await _open(
      tester,
      pins:
          'pins: [{label: "Forge", x: 0.25, y: 0.5, visibility: "players"}]\n',
    );
    final before = tester.getSize(find.byType(PinMarker));
    final pictureBefore = _picture(tester);
    await _tap(tester, find.byTooltip('Zoom in'));
    await _tap(tester, find.byTooltip('Zoom in'));
    await tester.pump(const Duration(milliseconds: 50));
    final after = tester.getSize(find.byType(PinMarker));
    expect(after.width, closeTo(before.width, 0.5));
    expect(after.height, closeTo(before.height, 0.5));
    // The marker's tip (bottom centre) is at 25% across and 50% down.
    final picture = _picture(tester);
    expect(picture.width, greaterThan(pictureBefore.width * 2));
    final tip = tester.getRect(find.byType(PinMarker)).bottomCenter;
    expect(tip.dx, closeTo(picture.left + picture.width * 0.25, 1));
    expect(tip.dy, closeTo(picture.top + picture.height * 0.5, 1));
  });

  testWidgets('a corner click lands in the matching corner', (tester) async {
    final h = await _open(tester);
    await _tap(tester, find.text('Edit pins'));
    final rect = _picture(tester);
    await tester.tapAt(rect.topLeft + const Offset(4, 4));
    await _dialog(tester);
    await _tap(tester, find.text('Save pin'));
    await tester.pump(const Duration(seconds: 2));
    await settle(tester);
    final pin = _saved(h).single;
    expect(pin.x, lessThan(0.05));
    expect(pin.y, lessThan(0.05));
  });

  testWidgets('cancelling a new pin leaves no pin behind', (tester) async {
    final h = await _open(tester);
    await _tap(tester, find.text('Edit pins'));
    await tester.tapAt(_picture(tester).center);
    await _dialog(tester);
    await _tap(tester, find.text('Cancel'));
    await tester.pump(const Duration(seconds: 2));
    expect(_saved(h), isEmpty);
  });

  testWidgets('a pin without coordinates waits in the tray and can be placed', (
    tester,
  ) async {
    final h = await _open(
      tester,
      pins: 'pins: [{label: "Smuggler hatch", visibility: "dm"}]\n',
    );
    expect(find.text('Not placed yet (1)'), findsOneWidget);
    expect(find.byType(PinMarker), findsNothing);
    await _tap(tester, find.text('Edit pins'));
    await _tap(tester, find.text('Place'));
    await tester.pump(const Duration(seconds: 2));
    await settle(tester);
    expect(find.text('Not placed yet (1)'), findsNothing);
    final pin = _saved(h).single;
    expect((pin.x, pin.y), (0.5, 0.5));
    expect(find.byType(PinMarker), findsOneWidget);
  });

  testWidgets('dragging a tray pin onto the picture places it there', (
    tester,
  ) async {
    final h = await _open(tester, pins: 'pins: [{label: "Hatch"}]\n');
    await _tap(tester, find.text('Edit pins'));
    final rect = _picture(tester);
    final drop = rect.topLeft + Offset(rect.width * 0.25, rect.height * 0.75);
    final gesture = await tester.startGesture(
      tester.getCenter(find.text('Hatch').first),
    );
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.moveTo(drop);
    await tester.pump(const Duration(milliseconds: 100));
    await gesture.up();
    await settle(tester);
    await tester.pump(const Duration(seconds: 2));
    final pin = _saved(h).single;
    expect(pin.x, closeTo(0.25, 0.03));
    expect(pin.y, closeTo(0.75, 0.03));
  });

  testWidgets('a pin card shows the linked entry and opens it', (tester) async {
    final h = await _open(
      tester,
      pins: 'pins: [{label: "Forge", ref: "npc/marta-ironvale", x: 0.4, y: 0.4, visibility: "players"}]\n',
    );
    await _tap(tester, find.byType(PinMarker));
    expect(find.text('Marta Ironvale'), findsWidgets);
    await _tap(tester, find.text('Open'));
    expect(
      h.app.campaign!.draft?.ref,
      const EntityRef('npc', 'marta-ironvale'),
    );
  });

  testWidgets('a pin card for a missing entry can create the stub', (
    tester,
  ) async {
    final h = await _open(
      tester,
      pins: 'pins: [{label: "Shrine", ref: "npc/old-nell", x: 0.4, y: 0.4, visibility: "players"}]\n',
    );
    const ref = EntityRef('npc', 'old-nell');
    expect(h.app.campaign!.repo.index[ref], isNull);
    await _tap(tester, find.byType(PinMarker));
    expect(find.text('npc/old-nell (missing)'), findsWidgets);
    await _tap(
      tester,
      find.descendant(
        of: find.byType(AlertDialog),
        matching: find.text('Create stub'),
      ),
    );
    expect(h.app.campaign!.repo.index[ref], isNotNull);
  });

  testWidgets('the players preview hides DM only pins everywhere', (
    tester,
  ) async {
    final h = await _open(
      tester,
      pins:
          'pins: [{label: "Public dock", x: 0.2, y: 0.2, visibility: "players"}, '
          '{label: "Secret hatch", x: 0.6, y: 0.6, visibility: "dm", note: "trapdoor"}, '
          '{label: "Unplaced secret", visibility: "dm"}]\n',
    );
    expect(find.text('Secret hatch'), findsWidgets);
    h.app.campaign!.togglePlayersView();
    await settle(tester);
    await tester.pump();
    // ignore: avoid_print
    print(
      'DBG ${find.byType(Text).evaluate().map((e) => (e.widget as Text).data).skip(5).take(40).toList()}',
    );
    expect(find.text('Public dock'), findsWidgets);
    expect(find.text('Secret hatch'), findsNothing);
    expect(find.text('Unplaced secret'), findsNothing);
    expect(find.textContaining('trapdoor'), findsNothing);
    expect(find.text('Edit pins'), findsNothing);
  });

  testWidgets('a map with no picture says so and still lists its pins', (
    tester,
  ) async {
    final h = await Harness.create(tester, sample: true);
    File(p.join(h.samplePath, _path))
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(
        '---\nforge: 1\ntype: "map"\nid: "docks"\nname: "Docks"\n'
        'pins: [{label: "Idea"}]\n---\n',
      );
    await h.pump(tester);
    tester.view.physicalSize = const Size(1800, 1100);
    await h.openSample(tester);
    // ignore: unawaited_futures
    h.app.campaign!.openEntry(_map);
    await settle(tester);
    expect(find.text('No picture for this map yet'), findsOneWidget);
    expect(find.text('Idea'), findsWidgets);
  });
}
