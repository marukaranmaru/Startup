import '../models/product.dart';

/// Built-in sample products for DEMO=true builds (screenshots, offline try-out).
class DemoData {
  static final _items = <String, Map<String, dynamic>>{
    '0000000000017': {
      'code': '0000000000017',
      'product_name': 'Chocolate Hazelnut Spread',
      'brands': 'Sample Foods',
      'quantity': '400 g',
      'serving_size': '2 tbsp (37 g)',
      'serving_quantity': 37,
      'ingredients_text':
          'Sugar, palm oil, hazelnuts (13%), skimmed milk powder (8.7%), fat-reduced cocoa (7.4%), emulsifier (soy lecithin), flavouring (vanillin)',
      'nutriments': {
        'energy-kj_100g': 2252, 'energy-kcal_100g': 539, 'fat_100g': 30.9,
        'saturated-fat_100g': 10.6, 'sugars_100g': 56.3, 'fiber_100g': 0,
        'proteins_100g': 6.3, 'salt_100g': 0.107,
      },
      'additives_tags': ['en:e322'],
      'labels_tags': <String>[],
      'categories_tags': ['en:spreads', 'en:sweet-spreads', 'en:hazelnut-spreads'],
      'allergens_tags': ['en:milk', 'en:nuts', 'en:soybeans'],
      'ingredients_analysis_tags': ['en:palm-oil', 'en:non-vegan', 'en:vegetarian'],
    },
    '0000000000024': {
      'code': '0000000000024',
      'product_name': 'Organic Peanut Butter, 100% peanuts',
      'brands': 'Sample Foods',
      'quantity': '340 g',
      'ingredients_text': 'Roasted organic peanuts',
      'nutriments': {
        'energy-kj_100g': 2580, 'energy-kcal_100g': 617, 'fat_100g': 49,
        'saturated-fat_100g': 7.0, 'sugars_100g': 4.0, 'fiber_100g': 8.0,
        'proteins_100g': 26, 'salt_100g': 0.02, 'fruits-vegetables-nuts_100g': 100,
      },
      'additives_tags': <String>[],
      'labels_tags': ['en:organic'],
      'categories_tags': ['en:spreads', 'en:nut-butters'],
      'allergens_tags': ['en:peanuts'],
      'ingredients_analysis_tags': ['en:palm-oil-free', 'en:vegan', 'en:vegetarian'],
    },
    '0000000000031': {
      'code': '0000000000031',
      'product_name': 'Plain Greek Yogurt 0%',
      'brands': 'Sample Dairy',
      'quantity': '500 g',
      'ingredients_text': 'Pasteurised skimmed milk, live cultures',
      'nutriments': {
        'energy-kj_100g': 230, 'energy-kcal_100g': 54, 'fat_100g': 0.2,
        'saturated-fat_100g': 0.1, 'sugars_100g': 3.2, 'fiber_100g': 0,
        'proteins_100g': 10.3, 'salt_100g': 0.1,
      },
      'additives_tags': <String>[],
      'labels_tags': <String>[],
      'categories_tags': ['en:dairies', 'en:yogurts', 'en:greek-yogurts'],
      'allergens_tags': ['en:milk'],
      'ingredients_analysis_tags': ['en:non-vegan', 'en:vegetarian'],
    },
    '0000000000048': {
      'code': '0000000000048',
      'product_name': 'Cola Soft Drink',
      'brands': 'Sample Drinks',
      'quantity': '330 ml',
      'serving_size': '1 can (330 ml)',
      'serving_quantity': 330,
      'ingredients_text':
          'Carbonated water, sugar, colour (sulphite ammonia caramel E150d), acid (phosphoric acid), natural flavourings, caffeine',
      'nutriments': {
        'energy-kj_100g': 180, 'energy-kcal_100g': 42, 'fat_100g': 0,
        'saturated-fat_100g': 0, 'sugars_100g': 10.6, 'proteins_100g': 0, 'salt_100g': 0,
      },
      'additives_tags': ['en:e150d', 'en:e338'],
      'labels_tags': <String>[],
      'categories_tags': ['en:beverages', 'en:carbonated-drinks', 'en:sodas', 'en:colas'],
      'allergens_tags': <String>[],
      'ingredients_analysis_tags': ['en:vegan', 'en:vegetarian'],
    },
    '0000000000055': {
      'code': '0000000000055',
      'product_name': 'Rolled Oats',
      'brands': 'Sample Grains',
      'quantity': '1 kg',
      'ingredients_text': 'Whole grain rolled oats',
      'nutriments': {
        'energy-kj_100g': 1580, 'energy-kcal_100g': 375, 'fat_100g': 8.0,
        'saturated-fat_100g': 1.4, 'sugars_100g': 1.0, 'fiber_100g': 9.0,
        'proteins_100g': 13, 'salt_100g': 0.01,
      },
      'additives_tags': <String>[],
      'labels_tags': <String>[],
      'categories_tags': ['en:cereals-and-potatoes', 'en:breakfast-cereals', 'en:rolled-oats'],
      'allergens_tags': ['en:gluten'],
      'ingredients_analysis_tags': ['en:vegan', 'en:vegetarian', 'en:palm-oil-free'],
    },
    '0000000000062': {
      'code': '0000000000062',
      'product_name': 'Smoked Ham Slices',
      'brands': 'Sample Deli',
      'quantity': '150 g',
      'ingredients_text': 'Pork (90%), water, salt, dextrose, stabiliser (sodium triphosphate), antioxidant (sodium ascorbate), preservative (sodium nitrite)',
      'nutriments': {
        'energy-kj_100g': 460, 'energy-kcal_100g': 109, 'fat_100g': 3.0,
        'saturated-fat_100g': 1.1, 'sugars_100g': 0.8, 'proteins_100g': 20, 'salt_100g': 2.1,
      },
      'additives_tags': ['en:e451', 'en:e301', 'en:e250'],
      'labels_tags': <String>[],
      'categories_tags': ['en:meats', 'en:hams'],
      'allergens_tags': <String>[],
      'ingredients_analysis_tags': ['en:non-vegan', 'en:non-vegetarian'],
    },
    '0000000000079': {
      'code': '0000000000079',
      'product_name': 'Sparkling Water, Lemon',
      'brands': 'Sample Drinks',
      'quantity': '500 ml',
      'ingredients_text': 'Carbonated natural mineral water, natural lemon flavour',
      'nutriments': {'energy-kj_100g': 0, 'energy-kcal_100g': 0, 'sugars_100g': 0, 'salt_100g': 0.01},
      'additives_tags': <String>[],
      'labels_tags': <String>[],
      'categories_tags': ['en:beverages', 'en:waters', 'en:flavoured-waters'],
      'allergens_tags': <String>[],
      'ingredients_analysis_tags': ['en:vegan', 'en:vegetarian'],
    },
  };

  static const _alts = {
    '0000000000017': ['0000000000024'],
    '0000000000048': ['0000000000079'],
  };

  static Product? product(String code) {
    final m = _items[code];
    return m == null ? null : Product.fromOff(m);
  }

  static List<Product> alternatives(Product p) =>
      (_alts[p.code] ?? const <String>[]).map((c) => product(c)!).toList();

  static List<String> get codes => _items.keys.toList();
}
