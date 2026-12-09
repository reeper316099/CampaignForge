import 'package:campaign_forge/domain/export/player_view.dart';
import 'package:campaign_forge/domain/maps/pins.dart';
import 'package:flutter_test/flutter_test.dart';

import '../support/packs.dart';

const _w = 2000.0;
const _h = 1000.0;

void main() {
  group('pin position and zoom', () {
    // A pin at the exact centre of the picture is always at the centre of the
    // drawn picture, whatever the zoom or pan.
    for (final scale in [0.25, 0.5, 1.0, 2.0, 4.0, 8.0]) {
      test('round trip at zoom $scale', () {
        final t = MapTransform(scale: scale, dx: -137.5, dy: 42);
        for (final (x, y) in [
          (0.0, 0.0),
          (0.5, 0.5),
          (1.0, 1.0),
          (0.123, 0.987),
        ]) {
          final screen = t.pinToScreen(x, y, _w, _h);
          final back = t.screenToPin(screen, _w, _h)!;
          expect(back.x, closeTo(x, 1e-9));
          expect(back.y, closeTo(y, 1e-9));
        }
      });

      test('hand-checked point at zoom $scale', () {
        // Pin (0.25, 0.5) is at picture pixel (500, 500).
        final t = MapTransform(scale: scale, dx: 10, dy: 20);
        final screen = t.pinToScreen(0.25, 0.5, _w, _h);
        expect(screen.x, closeTo(500 * scale + 10, 1e-9));
        expect(screen.y, closeTo(500 * scale + 20, 1e-9));
      });

      test(
        'a drag of 50 screen pixels moves the pin 50/zoom picture pixels at $scale',
        () {
          final moved = dragPin((x: 0.5, y: 0.5), 50, 0, scale, _w, _h);
          expect((moved.x - 0.5) * _w, closeTo(50 / scale, 1e-6));
          expect(moved.y, 0.5);
        },
      );
    }

    test('clicks outside the picture are clamped onto its edge', () {
      const t = MapTransform(scale: 1, dx: 100, dy: 100);
      final p = t.screenToPin((x: 0, y: 5000), _w, _h)!;
      expect((p.x, p.y), (0.0, 1.0));
    });

    test('a picture with no size gives no position', () {
      expect(const MapTransform().screenToPin((x: 1, y: 1), 0, 100), isNull);
    });

    test('drags cannot leave the picture', () {
      final p = dragPin((x: 0.99, y: 0.01), 5000, -5000, 1, _w, _h);
      expect((p.x, p.y), (1.0, 0.0));
    });
  });

  group('fit', () {
    test('a wide picture fills the width and is centred vertically', () {
      final t = fitTransform(1000, 1000, _w, _h);
      expect(t.scale, 0.5);
      expect(t.dx, 0);
      expect(t.dy, 250);
      expect(t.pinToScreen(0.5, 0.5, _w, _h).y, 500);
    });

    test('a tall picture fills the height', () {
      final t = fitTransform(1000, 500, 400, 1000);
      expect(t.scale, 0.5);
      expect(t.dx, 400);
    });

    test('empty sizes do not divide by zero', () {
      expect(fitTransform(0, 0, 0, 0).scale, 1);
    });
  });

  group('zoom', () {
    test('the point under the cursor does not move', () {
      const t = MapTransform(scale: 0.5, dx: 30, dy: -20);
      const c = (x: 400.0, y: 300.0);
      for (final f in [2.0, 0.5, 3.3]) {
        final scene = t.toScene(c);
        final z = zoomAbout(t, c, f);
        final after = z.toScreen(scene);
        expect(after.x, closeTo(c.x, 1e-9));
        expect(after.y, closeTo(c.y, 1e-9));
        expect(z.scale, closeTo(0.5 * f, 1e-9));
      }
    });

    test('zoom stops at its limits', () {
      expect(
        zoomAbout(const MapTransform(scale: 15), (x: 0, y: 0), 10).scale,
        16,
      );
      expect(
        zoomAbout(const MapTransform(scale: 0.06), (x: 0, y: 0), 0.1).scale,
        0.05,
      );
    });
  });

  group('pins in front matter', () {
    test('read, skip junk, and write back without losing anything', () {
      final data = [
        {
          'label': 'Forge',
          'ref': 'npc/a',
          'x': 0.25,
          'y': 0.5,
          'visibility': 'players',
          'note': 'n',
        },
        {'label': 'Hatch', 'visibility': 'dm'},
        {'label': 'Half', 'x': 0.5},
        {'x': 0.1, 'y': 0.1},
        'junk',
        {'label': 'Far', 'x': 7, 'y': -3},
      ];
      final pins = parsePins(data);
      expect(pins.map((p) => p.label), ['Forge', 'Hatch', 'Half', 'Far']);
      expect(pins[1].placed, isFalse);
      expect(pins[2].placed, isFalse); // one coordinate is not a place
      expect((pins[3].x, pins[3].y), (1.0, 0.0)); // clamped
      expect(pinsToData(parsePins(pinsToData(pins))), pinsToData(pins));
      expect(pins[0].toData(), data[0]);
      expect(pins[1].toData(), {'label': 'Hatch', 'visibility': 'dm'});
    });

    test('a missing visibility means DM only', () {
      expect(
        parsePins([
          {'label': 'x'},
        ]).single.visibility,
        pinDm,
      );
      expect(
        parsePins([
          {'label': 'x', 'visibility': 'everyone'},
        ]).single.visibility,
        pinDm,
      );
    });

    test('coordinates are rounded to four places', () {
      final pin = const MapPin(label: 'a', x: 0.123456789, y: 0.5);
      expect(pin.toData()['x'], 0.1235);
    });

    test('unplace sends a pin back to the tray', () {
      final pin = const MapPin(
        label: 'a',
        x: 0.1,
        y: 0.2,
      ).copyWith(unplace: true);
      expect(pin.placed, isFalse);
      expect(pin.toData().containsKey('x'), isFalse);
    });
  });

  group('players', () {
    final type = shippedPack('dnd5e-srd').type('map')!;
    bool canSee(r) => true;

    test('only players pins survive, even when the file says otherwise', () {
      final data = playerData(type, {
        'name': 'Docks',
        'pins': [
          {'label': 'Public', 'visibility': 'players', 'x': 0.1, 'y': 0.1},
          {
            'label': 'Secret',
            'visibility': 'dm',
            'x': 0.2,
            'y': 0.2,
            'note': 'hidden',
          },
          {'label': 'Unmarked', 'x': 0.3, 'y': 0.3},
        ],
      }, canSee);
      final pins = data['pins']! as List<Object?>;
      expect(pins, hasLength(1));
      expect('$pins', isNot(contains('Secret')));
      expect('$pins', isNot(contains('hidden')));
      expect('$pins', isNot(contains('Unmarked')));
      expect(playerPins(parsePins(pins)).single.label, 'Public');
    });

    test(
      'a public pin linked to a hidden entry loses the link, not the pin',
      () {
        final data = playerData(type, {
          'name': 'Docks',
          'pins': [
            {
              'label': 'Forge',
              'ref': 'npc/secret-agent',
              'visibility': 'players',
              'x': 0.1,
              'y': 0.1,
            },
          ],
        }, (r) => false);
        final pin =
            (data['pins']! as List<Object?>).single! as Map<String, Object?>;
        expect(pin.containsKey('ref'), isFalse);
        expect(pin['label'], 'Forge');
      },
    );
  });
}
