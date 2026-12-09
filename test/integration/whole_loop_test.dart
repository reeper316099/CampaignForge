// The whole loop, once per pack: create a campaign, build the prompt, import a
// good reply, see a bad reply fail and get a fix request, accept, check the
// badges, edit and review, add a picture, place a pin, export for players,
// check nothing secret left, and undo the import.
import 'dart:io';
import 'dart:typed_data';

import 'package:campaign_forge/data/campaign_export.dart';
import 'package:campaign_forge/data/campaign_repo.dart';
import 'package:campaign_forge/domain/campaign/provenance.dart';
import 'package:campaign_forge/domain/export/export_core.dart';
import 'package:campaign_forge/domain/format/entity_ref.dart';
import 'package:campaign_forge/domain/importing/import_session.dart';
import 'package:campaign_forge/domain/pack/entity_file.dart';
import 'package:campaign_forge/domain/pack/pack_model.dart';
import 'package:campaign_forge/ui/ai_studio/studio_controller.dart';
import 'package:campaign_forge/ui/campaign/campaign_controller.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:image/image.dart' as img;

import '../support/packs.dart';
import '../support/ui_harness.dart';

String _file(
  PackDefinition pack,
  String type,
  String id,
  String name, {
  required String visibility,
  String body = 'Text.',
}) {
  final t = pack.type(type)!;
  final data = <String, Object?>{
    ...(t.exampleData['front_matter'] as Map<String, Object?>? ??
        t.exampleData),
    'forge': 1,
    'type': type,
    'id': id,
    'name': name,
    'summary': 'About $name.',
    'visibility': visibility,
  }..remove('tags');
  final text = serializeEntity(t, data, body);
  return '=====FORGE FILE: entities/${t.plural}/$id.md=====\n$text=====END FORGE FILE=====\n';
}

void main() {
  for (final packId in ['generic', 'dnd5e-srd']) {
    test('the whole loop with the $packId pack', () async {
      final pack = shippedPack(packId);
      final tmp = await Directory.systemTemp.createTemp('forge_loop_');
      addTearDown(() => tmp.delete(recursive: true));
      final repo = await CampaignRepo.create(
        parent: tmp,
        pack: pack,
        title: 'Loop $packId',
      );
      await repo.rescan();
      final platform = FakePlatform();
      final c = CampaignController(repo, platform: platform);
      addTearDown(c.dispose);
      final studio = c.studio;

      // 1. The prompt carries the request and the rules.
      studio.request = 'Two dockside characters and a hideout';
      await studio.rebuild();
      expect(studio.prompt, contains('Two dockside characters'));
      expect(studio.prompt, contains('=====FORGE FILE'));

      // 2. A bad reply fails and produces a fix request.
      await studio.checkPaste(
        '=====FORGE FILE: entities/npcs/wrong.md=====\n---\nforge: 1\n'
        'type: "npc"\nid: "other"\nname: "Wrong"\n---\nText.\n'
        '=====END FORGE FILE=====\n',
      );
      expect(studio.session!.items.single.kind, ItemKind.invalid);
      expect(studio.fixRequest, contains('must match the file name "wrong"'));
      expect(
        studio.fixRequest,
        contains('=====FORGE FILE: entities/npcs/wrong.md'),
      );
      studio.discard();

      // 3. A good reply is checked and accepted.
      final reply = [
        _file(
          pack,
          'npc',
          'ada-quill',
          'Ada Quill',
          visibility: 'players',
          body: 'Ada sells maps.\n\n> [!dm]\n> qzxsecretbody\n',
        ),
        _file(pack, 'npc', 'bo-reed', 'Bo Reed', visibility: 'players'),
        _file(pack, 'location', 'qzxhideout', 'Hideout', visibility: 'dm'),
      ].join('\n');
      await studio.checkPaste(reply);
      final items = studio.session!.items;
      expect(
        items.map((i) => i.kind),
        everyElement(ItemKind.fresh),
        reason: items.map((i) => i.issues).join(),
      );
      studio.acceptAllNew();
      await studio.apply();
      final record = (studio.stage as ImportDone).record;
      expect(record.files, hasLength(3));

      // 4. Badges: drafts first, then edited, then reviewed.
      const ada = EntityRef('npc', 'ada-quill');
      const bo = EntityRef('npc', 'bo-reed');
      expect(repo.originOf(ada), Origin.aiDraft);
      expect(repo.originOf(bo), Origin.aiDraft);
      final entry = repo.index[ada]!;
      final text = File('${repo.files.root}/${entry.path}').readAsStringSync();
      expect(text, contains('qzxsecretbody'));
      final parsed = parseEntity(pack: pack, path: entry.path, content: text);
      final saved = await repo.save(
        ada,
        {...parsed.data!, 'summary': 'Edited by a human.'},
        parsed.body,
        baseHash: entry.contentHash,
      );
      expect(saved, isA<Object>());
      expect(repo.originOf(ada), Origin.aiEdited);
      await c.markReviewed([bo]);
      expect(repo.originOf(bo), Origin.aiReviewed);

      // 5. A picture and a pin.
      final png = Uint8List.fromList(
        img.encodePng(img.Image(width: 40, height: 20)),
      );
      final path = await c.addImage(png, folder: 'maps', name: 'quay');
      expect(path, isNotNull);
      final map = await repo.createEntity('map', 'Quay');
      final mapEntry = repo.index[map]!;
      final mapText = File('${repo.files.root}/${mapEntry.path}')
          .readAsStringSync();
      final mapParsed = parseEntity(
        pack: pack,
        path: mapEntry.path,
        content: mapText,
      );
      await repo.save(
        map,
        {
          ...mapParsed.data!,
          'visibility': 'players',
          'image': path,
          'pins': [
            {'label': 'Lamp', 'x': 0.25, 'y': 0.5, 'visibility': 'players'},
            {'label': 'qzxdmpin', 'x': 0.7, 'y': 0.2, 'visibility': 'dm'},
          ],
        },
        mapParsed.body,
        baseHash: mapEntry.contentHash,
      );

      // 6. Player-safe export, then the leak scan.
      final plan = await buildExportPlan(
        root: repo.files.root,
        pack: pack,
        title: 'Loop',
        request: const ExportRequest(
          audience: ExportAudience.players,
          format: ExportFormat.markdown,
        ),
      );
      final everything = [
        for (final f in plan.files) '${f.path}\n${f.text}',
        ...plan.copies,
      ].join('\n').toLowerCase();
      expect(everything, isNot(contains('qzx')));
      expect(everything, contains('ada quill'));
      expect(everything, contains('lamp'));
      expect(plan.copies, [path]);
      expect(
        plan.files.map((f) => f.path),
        isNot(contains(contains('qzxhideout'))),
      );

      // 7. Undo removes what was untouched and keeps what a human changed.
      await studio.undo(record.id);
      await repo.rescan();
      expect(repo.index[ada], isNotNull, reason: 'edited entry is kept');
      expect(repo.index[bo], isNull);
      expect(repo.index[const EntityRef('location', 'qzxhideout')], isNull);
      expect(studio.message, contains('was changed after the import'));
    });
  }
}
