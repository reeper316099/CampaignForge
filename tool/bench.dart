// Speed numbers for a compiled build (no test overhead).
//
// Usage: dart compile exe tool/bench.dart -o /tmp/forge_bench && /tmp/forge_bench
import 'dart:io';
import 'dart:math';

import 'package:campaign_forge/data/indexer.dart';
import 'package:campaign_forge/domain/campaign/index.dart';
import 'package:campaign_forge/domain/campaign/search.dart';

import '../test/support/packs.dart';
import 'gen_campaign.dart';

Future<void> main() async {
  final folder = Directory.systemTemp.createTempSync('forge_bench_').path;
  generateCampaign(folder);
  final pack = shippedPack('generic');
  final times = <int>[];
  late CampaignIndex index;
  for (var run = 0; run < 3; run++) {
    final watch = Stopwatch()..start();
    final scan = await scanInBackground(folder, pack);
    index = CampaignIndex(scan?.entries ?? [], scan?.broken ?? []);
    times.add(watch.elapsedMilliseconds);
  }
  var worst = 0;
  for (final query in ['amber', 'harbor 19', 'lantern moss peat', 'zzzz']) {
    for (var i = 0; i < 20; i++) {
      final timer = Stopwatch()..start();
      search(index, query);
      worst = max(worst, timer.elapsedMicroseconds);
    }
  }
  // ignore: avoid_print
  print(
    '${index.entries.length} entries; open+index runs: ${times.join(', ')} ms; '
    'worst search ${(worst / 1000).toStringAsFixed(2)} ms',
  );
  Directory(folder).deleteSync(recursive: true);
}
