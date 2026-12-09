import 'dart:io';
import 'dart:typed_data';

import 'package:campaign_forge/data/campaign_files.dart';
import 'package:campaign_forge/data/campaign_images.dart';
import 'package:campaign_forge/domain/campaign/image_check.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;
import 'package:path/path.dart' as p;

Uint8List _png(int width, int height) =>
    img.encodePng(img.Image(width: width, height: height));

/// The checksum PNG puts after each chunk.
int _crc32(List<int> bytes) {
  var crc = 0xFFFFFFFF;
  for (final byte in bytes) {
    crc ^= byte;
    for (var i = 0; i < 8; i++) {
      crc = crc.isOdd ? 0xEDB88320 ^ (crc >> 1) : crc >> 1;
    }
  }
  return crc ^ 0xFFFFFFFF;
}

/// A tiny PNG whose header claims to be enormous.
Uint8List _pixelBomb() {
  final bytes = Uint8List.fromList(_png(2, 2));
  // IHDR: width at 16, height at 20, CRC at 29 over bytes 12..28.
  final data = ByteData.sublistView(bytes)
    ..setUint32(16, 20000)
    ..setUint32(20, 20000);
  data.setUint32(29, _crc32(bytes.sublist(12, 29)));
  return bytes;
}

String _reason(Uint8List bytes) => switch (checkImage(bytes)) {
  BadImage(:final reason) => reason,
  GoodImage(:final type) => 'accepted ${type.name}',
};

void main() {
  late Directory root;
  late CampaignFiles files;

  setUp(() async {
    root = await Directory.systemTemp.createTemp('forge_img');
    files = CampaignFiles(root.path);
  });
  tearDown(() => root.delete(recursive: true));

  Future<ImageImport> add(Uint8List bytes, [String name = 'Marta']) =>
      importImage(files, bytes: bytes, folder: 'npcs', name: name);

  test('accepts the four formats by content', () {
    final picture = img.Image(width: 3, height: 2);
    expect(_reason(img.encodePng(picture)), 'accepted png');
    expect(_reason(img.encodeJpg(picture)), 'accepted jpeg');
    expect(_reason(img.encodeGif(picture)), 'accepted gif');
    // A 1×1 lossless WebP.
    expect(
      _reason(
        Uint8List.fromList([
          ...'RIFF'.codeUnits, 26, 0, 0, 0, ...'WEBPVP8L'.codeUnits, //
          13, 0, 0, 0, 0x2f, 0, 0, 0, 0x10, 0x07, 0x10, 0x11, 0x11, 0x88, 0x88,
          0xfe, 0x07, 0,
        ]),
      ),
      'accepted webp',
    );
  });

  test('refuses scripts, disguises, damage and bombs', () {
    final svg = Uint8List.fromList(
      '<svg xmlns="http://www.w3.org/2000/svg"><script/></svg>'.codeUnits,
    );
    expect(_reason(svg), contains('only PNG'));
    expect(
      _reason(Uint8List.fromList('MZ\u0000\u0000'.codeUnits)),
      contains('only PNG'),
    );
    expect(
      _reason(Uint8List.fromList(_png(4, 4).sublist(0, 12))),
      contains('damaged'),
    );
    expect(_reason(_pixelBomb()), contains('40 million'));
    expect(_reason(Uint8List(maxImageBytes + 1)), contains('20 MB'));
    expect(makeThumbnail(_pixelBomb()), isNull);
  });

  test('stores under assets with a thumbnail and never overwrites', () async {
    final first = await add(_png(1000, 500));
    final second = await add(_png(10, 10));
    expect((first as ImageAdded).path, 'assets/npcs/marta.png');
    expect((second as ImageAdded).path, 'assets/npcs/marta-2.png');
    final thumbnail = await readThumbnail(files, first.path);
    final decoded = img.decodePng(thumbnail!)!;
    expect((decoded.width, decoded.height), (400, 200));
  });

  test('a refused image writes nothing', () async {
    expect(await add(_pixelBomb()), isA<ImageRefused>());
    expect(Directory(p.join(root.path, 'assets')).existsSync(), isFalse);
  });

  test('a hostile name cannot leave the folder', () async {
    final added = await add(_png(2, 2), '../../etc/CON');
    expect((added as ImageAdded).path, startsWith('assets/npcs/'));
    expect(added.path, isNot(contains('..')));
  });

  test('reads only real images under assets', () async {
    await files.write('assets/npcs/fake.png', 'not a picture');
    await files.write('entities/secret.png', 'x');
    expect(readImage(files, 'assets/npcs/fake.png'), isNull);
    expect(readImage(files, 'entities/secret.png'), isNull);
    expect(readImage(files, 'assets/../entities/secret.png'), isNull);
    expect(readImage(files, '/etc/hosts'), isNull);
    expect(readImage(files, 'https://example.com/a.png'), isNull);
  });

  test('does not follow a symlink out of the campaign', () async {
    final outside = File(p.join(root.path, '..', 'forge_outside.png'))
      ..writeAsBytesSync(_png(2, 2));
    addTearDown(outside.deleteSync);
    await Directory(p.join(root.path, 'assets')).create();
    await Link(p.join(root.path, 'assets', 'a.png')).create(outside.path);
    expect(readImage(files, 'assets/a.png'), isNull);
    expect(await readThumbnail(files, 'assets/a.png'), isNull);
  }, skip: Platform.isWindows ? 'links need admin rights' : false);
}
