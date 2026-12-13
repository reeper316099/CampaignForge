import 'package:flutter_test/flutter_test.dart';

import '../../tool/check_design.dart';

void main() {
  List<String> problems(String code) => [
    for (final f in check('x.dart', code)) f.message,
  ];

  test('values on the scale pass', () {
    expect(
      problems(
        'EdgeInsets.symmetric(horizontal: 16, vertical: 8);\n'
        'SizedBox(width: 12);\n'
        'BorderRadius.circular(12);\n'
        'SizedBox(width: 300);',
      ),
      isEmpty,
    );
  });

  test('off-scale spacing, radii, colors and font sizes are reported', () {
    expect(problems('EdgeInsets.all(10);'), hasLength(1));
    expect(problems('SizedBox(height: 6);'), hasLength(1));
    expect(problems('BorderRadius.circular(9);'), hasLength(1));
    expect(problems('Color(0xFF112233);'), hasLength(1));
    expect(problems('final c = Colors.red;'), hasLength(1));
    expect(problems('TextStyle(fontSize: 13);'), hasLength(1));
  });

  test('transparent is fine and design-ok silences a line', () {
    expect(problems('final c = Colors.transparent;'), isEmpty);
    expect(
      problems('EdgeInsets.all(10); // design-ok: matches the OS'),
      isEmpty,
    );
  });
}
