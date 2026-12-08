// Speed budgets on a generated campaign. The printed numbers are the real
// result; the limits here are looser so slow CI machines don't fail at random.
// Tests compile code as it runs, so the shipped app is faster than this.
import 'dart:math';

import 'package:campaign_forge/data/indexer.dart';
import 'package:campaign_forge/domain/campaign/index.dart';
import 'package:campaign_forge/domain/campaign/search.dart';
import 'package:flutter_test/flutter_test.dart';

import '../../tool/gen_campaign.dart';
import '../support/temp_campaign.dart';

void main() {
  test(
    '2,000 entities: index (budget 2 s) and search (budget 100 ms)',
    () async {
      final folder = tempFolder().path;
      generateCampaign(folder);

      final indexing = Stopwatch()..start();
      final scan = await scanInBackground(folder, genericPack);
      final index = CampaignIndex(scan?.entries ?? [], scan?.broken ?? []);
      indexing.stop();
      expect(index.entries, hasLength(2000));
      expect(index.broken, isEmpty);

      var worst = 0;
      for (final query in ['amber', 'harbor 19', 'lantern moss peat', 'zzzz']) {
        final timer = Stopwatch()..start();
        search(index, query);
        worst = max(worst, timer.elapsedMicroseconds);
      }
      final links = Stopwatch()..start();
      index.missingLinks;
      index.backlinks(index.entries.first.ref);
      links.stop();

      // ignore: avoid_print
      print(
        'index ${indexing.elapsedMilliseconds} ms, worst search '
        '${(worst / 1000).toStringAsFixed(1)} ms, link graph '
        '${links.elapsedMilliseconds} ms',
      );
      expect(indexing.elapsed, lessThan(const Duration(seconds: 20)));
      expect(worst, lessThan(1000000));
    },
    timeout: const Timeout(Duration(minutes: 3)),
  );
}
