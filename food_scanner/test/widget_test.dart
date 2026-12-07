import 'package:flutter_test/flutter_test.dart';
import 'package:food_scanner/services/demo_data.dart';
import 'package:food_scanner/services/scoring.dart';

void main() {
  test('healthy foods score higher than junk', () {
    int s(String code) => scoreProduct(DemoData.product(code)!).score;
    final oats = s('0000000000055');
    final yogurt = s('0000000000031');
    final spread = s('0000000000017');
    final cola = s('0000000000048');
    final ham = s('0000000000062');
    expect(oats, greaterThanOrEqualTo(75));
    expect(yogurt, greaterThanOrEqualTo(75));
    expect(spread, lessThan(50));
    expect(cola, lessThan(50));
    expect(ham, lessThanOrEqualTo(49)); // high-concern additive caps the score
  });

  test('diet warnings', () {
    final spread = DemoData.product('0000000000017')!;
    final r = scoreProduct(spread, prefs: {'vegan', 'palm_oil_free', 'no_nuts'});
    expect(r.warnings, containsAll(['Not vegan', 'Contains palm oil', 'Contains tree nuts']));
  });
}
