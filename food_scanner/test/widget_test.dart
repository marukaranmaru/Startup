import 'package:flutter_test/flutter_test.dart';
import 'package:food_scanner/models/product.dart';
import 'package:food_scanner/services/catalog.dart';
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

  test('per-serving nutrition matches the package label', () {
    // 25 g sugar per 100 g, 35 g serving -> label says ~9 g.
    final p = Product.fromOff({
      'code': '1',
      'product_name': 'Granola bar',
      'serving_size': '1 bar (35 g)',
      'serving_quantity': '35',
      'nutriments': {'sugars_100g': 25, 'sodium_100g': '0.2'},
    });
    expect(p.per100('sugars'), 25);
    expect(p.perServing('sugars'), closeTo(8.75, 0.01));
    final sugar = scoreProduct(p).nutrients.firstWhere((n) => n.name == 'Sugar');
    expect(sugar.value, 25);
    expect(sugar.perServing, closeTo(8.75, 0.01));

    // Open Food Facts' own per-serving figure wins when present.
    final q = Product.fromOff({
      'code': '2',
      'nutriments': {'sugars_100g': 25, 'sugars_serving': 9},
    });
    expect(q.perServing('sugars'), 9);
  });

  test('food groups for the Food Explorer page', () {
    expect(foodGroup(['en:beverages', 'en:sodas']), 'Drinks');
    expect(foodGroup(['en:plant-based-foods', 'en:breakfast-cereals']), 'Cereals & breakfast');
    expect(foodGroup(['en:snacks', 'en:sweet-snacks', 'en:chocolates']), 'Sweets');
    expect(foodGroup(const []), 'Other');
    final item = CatalogItem.fromRow({
      'barcode': '1', 'name': 'Oats', 'categories': ['en:cereals', 'en:rolled-oats'],
      'score': 80, 'nutriscore_grade': 'A', 'scan_count': 3, 'analysis': ['en:vegan'],
    });
    expect(item.categoryLabel, 'Rolled oats');
    expect(item.nutriScore, 'a');
    expect(item.diet, 'Vegan');
  });

  test('nutrition facts are listed red to green', () {
    final p = Product.fromOff({
      'code': '3',
      'nutriments': {
        'sugars_100g': 40, // high -> red
        'fat_100g': 10, // moderate -> orange
        'saturated-fat_100g': 0.5, // low -> green
        'salt_100g': 2, // high -> red
        'fiber_100g': 8, // high fibre -> green
      },
    });
    final names = scoreProduct(p).nutrients.map((n) => n.name).toList();
    expect(names.indexOf('Sugar'), lessThan(names.indexOf('Fat')));
    expect(names.indexOf('Salt'), lessThan(names.indexOf('Fat')));
    expect(names.indexOf('Fat'), lessThan(names.indexOf('Saturated fat')));
    expect(names.indexOf('Fat'), lessThan(names.indexOf('Fibre')));
  });
}
