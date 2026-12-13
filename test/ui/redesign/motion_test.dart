// Arrival animations play normally and are skipped under reduced motion.
import 'package:campaign_forge/ui/kit/fade_slide_in.dart';
import 'package:campaign_forge/ui/kit/page_header.dart';
import 'package:campaign_forge/ui/theme/theme.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:material_ui/material_ui.dart';

Widget _wrap({required bool still, required Widget child}) => MaterialApp(
  theme: buildForgeTheme(Brightness.dark),
  home: MediaQuery(
    data: MediaQueryData(disableAnimations: still),
    child: child,
  ),
);

void main() {
  testWidgets('FadeSlideIn starts transparent, ends opaque', (tester) async {
    await tester.pumpWidget(
      _wrap(still: false, child: const FadeSlideIn(child: Text('hello'))),
    );
    expect(tester.widget<Opacity>(find.byType(Opacity)).opacity, 0);
    await tester.pump(const Duration(milliseconds: 400));
    expect(tester.widget<Opacity>(find.byType(Opacity)).opacity, 1);
  });

  testWidgets('FadeSlideIn does not animate under reduced motion', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(still: true, child: const FadeSlideIn(child: Text('hello'))),
    );
    expect(find.byType(Opacity), findsNothing);
    expect(find.text('hello'), findsOneWidget);
  });

  testWidgets('forge line is full width at once under reduced motion', (
    tester,
  ) async {
    await tester.pumpWidget(
      _wrap(
        still: true,
        child: const Scaffold(body: PageHeader(title: 'T')),
      ),
    );
    final box = tester.widget<SizedBox>(
      find
          .ancestor(
            of: find.byType(DecoratedBox).first,
            matching: find.byType(SizedBox),
          )
          .first,
    );
    expect(box.width, 84);
  });

  testWidgets('forge line draws in over time normally', (tester) async {
    await tester.pumpWidget(
      _wrap(
        still: false,
        child: const Scaffold(body: PageHeader(title: 'T')),
      ),
    );
    await tester.pump(const Duration(milliseconds: 10));
    final early = tester.getSize(find.byType(DecoratedBox).first).width;
    await tester.pump(const Duration(milliseconds: 400));
    final late = tester.getSize(find.byType(DecoratedBox).first).width;
    expect(early, lessThan(late));
    expect(late, 84);
  });
}
