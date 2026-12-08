import '../models/product.dart';
import 'additives.dart';

/// Turns text read from a photo of a food package (ingredients list and,
/// optionally, the nutrition facts panel) into a [Product] the app can score.
/// Pure Dart, so it can be unit-tested without a phone.
class LabelReader {
  // ---------------- Ingredients ----------------

  /// The ingredients part of the text read from the photo: everything after
  /// "Ingredients:" up to an allergen statement or other label text.
  /// When the word "ingredients" is not found, the whole text is used.
  static String extractIngredients(String raw) {
    var t = raw.replaceAll('\r', '');
    t = t.replaceAll(RegExp(r'-\n'), ''); // word split over two lines
    final start = RegExp(r'ingred[il1]ents?\s*[:;.]?', caseSensitive: false).firstMatch(t);
    if (start != null) t = t.substring(start.end);
    final end = RegExp(
      r'(\bcontains\s*:|\bcontains\s+(milk|wheat|soy|egg|peanut|tree nut|almond|fish|shellfish|sesame)'
      r'|\bmay contain\b|\ballergen|\ballergy advice\b|\bdistributed by\b|\bmanufactured (by|for|in)\b'
      r'|\bproduced (by|in)\b|\bnutrition facts\b|\bkeep refrigerated\b|\bstore in\b|\bbest before\b)',
      caseSensitive: false,
    ).firstMatch(t);
    if (end != null) t = t.substring(0, end.start);
    t = t.replaceAll(RegExp(r'\s+'), ' ').trim();
    return t.replaceAll(RegExp(r'^[\s:;.,]+|[\s;,]+$'), '');
  }

  /// The allergen statement on the label, e.g. "eggs, milk, wheat" from
  /// "CONTAINS: EGGS, MILK, WHEAT." Empty when there is none. ("Contains 2% or
  /// less of" inside the ingredients is not an allergen statement.)
  static String extractContains(String raw) {
    final t = raw.replaceAll('\r', '').replaceAll(RegExp(r'-\n'), '');
    final m = RegExp(
      r'\bcontains\s*:\s*|\bcontains\s+(?=(milk|wheat|soy|eggs?|peanuts?|tree nuts?|almonds?|fish|shellfish|sesame)\b)',
      caseSensitive: false,
    ).firstMatch(t);
    if (m == null) return '';
    var rest = t.substring(m.end);
    final end = RegExp(
      r'\.|\bmay contain\b|\bproduced\b|\bmanufactured\b|\bdistributed\b|\bnutrition\b|\bkeep\b|\bstore\b|\bbest\b|\n\s*\n',
      caseSensitive: false,
    ).firstMatch(rest);
    if (end != null) rest = rest.substring(0, end.start);
    if (rest.length > 120) rest = rest.substring(0, 120);
    return rest.replaceAll(RegExp(r'\s+'), ' ').trim();
  }

  // US names for common additives -> E-number.
  static const _aliases = <String, String>{
    'yellow 5': 'e102', 'yellow #5': 'e102', 'tartrazine': 'e102',
    'yellow 6': 'e110', 'yellow #6': 'e110', 'sunset yellow': 'e110',
    'red 40': 'e129', 'red #40': 'e129', 'allura red': 'e129',
    'red 3': 'e127', 'blue 1': 'e133', 'blue 2': 'e132',
    'caramel color': 'e150', 'caramel colour': 'e150',
    'titanium dioxide': 'e171',
    'potassium sorbate': 'e202', 'sorbic acid': 'e200',
    'sodium benzoate': 'e211', 'potassium benzoate': 'e212',
    'sulfur dioxide': 'e220', 'sulphur dioxide': 'e220', 'sodium bisulfite': 'e222',
    'potassium nitrite': 'e249', 'sodium nitrite': 'e250',
    'sodium nitrate': 'e251', 'potassium nitrate': 'e252',
    'calcium propionate': 'e282',
    'ascorbic acid': 'e300', 'tocopherols': 'e306', 'mixed tocopherols': 'e306',
    'bha': 'e320', 'bht': 'e321', 'tbhq': 'e319',
    'lecithin': 'e322', 'soy lecithin': 'e322', 'sunflower lecithin': 'e322',
    'citric acid': 'e330', 'phosphoric acid': 'e338',
    'carrageenan': 'e407', 'guar gum': 'e412', 'xanthan gum': 'e415',
    'polysorbate 80': 'e433', 'pectin': 'e440',
    'cellulose gum': 'e466', 'carboxymethylcellulose': 'e466',
    'mono and diglycerides': 'e471', 'mono- and diglycerides': 'e471', 'monoglycerides': 'e471',
    'sodium bicarbonate': 'e500', 'baking soda': 'e500',
    'monosodium glutamate': 'e621', 'msg': 'e621',
    'acesulfame potassium': 'e950', 'acesulfame k': 'e950',
    'aspartame': 'e951', 'cyclamate': 'e952', 'saccharin': 'e954', 'sucralose': 'e955',
  };

  /// Additives found in the ingredient text, as Open Food Facts style tags ("en:e330").
  static List<String> additiveTags(String ingredients) {
    final t = ingredients.toLowerCase();
    final found = <String>{};
    for (final m in RegExp(r'\be\s?-?(\d{3,4}[a-z]?)\b').allMatches(t)) {
      found.add('en:e${m.group(1)}');
    }
    final names = {..._aliases, ...additiveCodesByName()};
    names.forEach((name, code) {
      // Singular or plural: "potassium citrate" finds "Potassium citrates".
      final base = name.endsWith('s') ? name.substring(0, name.length - 1) : name;
      if (RegExp('(^|[^a-z])${RegExp.escape(base)}(s|es)?(\$|[^a-z])').hasMatch(t)) found.add('en:$code');
    });
    return found.toList();
  }

  static bool _has(String t, String pattern) => RegExp(pattern).hasMatch(t);

  /// Diet and palm oil tags in the Open Food Facts style. Left empty when unsure.
  static List<String> analysisTags(String ingredients) {
    final t = ingredients.toLowerCase();
    final tags = <String>[];
    final meat = _has(t,
        r'\b(beef|pork|chicken|turkey|lamb|mutton|bacon|ham|gelatin|gelatine|lard|anchov\w*|tuna|salmon|fish|shrimp|prawn|crab|meat|carmine|cochineal)\b');
    final animal = meat ||
        _has(t, r'\b(milk|whey|casein\w*|butter|cheese|cream|lactose|yogh?urt|eggs?|honey|ghee)\b');
    if (meat) {
      tags.addAll(['en:non-vegetarian', 'en:non-vegan']);
    } else if (animal) {
      tags.addAll(['en:vegetarian', 'en:non-vegan']);
    }
    if (t.contains('palm')) tags.add('en:palm-oil');
    return tags;
  }

  /// Allergen tags guessed from ingredient names.
  static List<String> allergenTags(String ingredients) {
    final t = ingredients.toLowerCase();
    return [
      if (_has(t, r'\b(milk|whey|casein\w*|butter|cheese|cream|lactose|yogh?urt|ghee)\b')) 'en:milk',
      if (_has(t, r'\b(wheat|barley|rye|malt|spelt|semolina|gluten)\b')) 'en:gluten',
      if (_has(t, r'\beggs?\b')) 'en:eggs',
      if (_has(t, r'\b(soy|soya|soybeans?)\b')) 'en:soybeans',
      if (_has(t, r'\bpeanuts?\b')) 'en:peanuts',
      if (_has(t, r'\b(almonds?|cashews?|hazelnuts?|walnuts?|pecans?|pistachios?|macadamias?|brazil nuts?|tree nuts?)\b'))
        'en:nuts',
      if (_has(t, r'\b(fish|anchov\w*|tuna|salmon|cod)\b')) 'en:fish',
      if (_has(t, r'\b(shrimp|prawns?|crab|lobster|crustaceans?)\b')) 'en:crustaceans',
      if (_has(t, r'\bsesame\b')) 'en:sesame-seeds',
    ];
  }

  // ---------------- Nutrition facts ----------------

  static const _num = r'(\d+(?:[.,]\d+)?)';

  static double? _first(String t, List<String> patterns) {
    for (final p in patterns) {
      final m = RegExp(p).firstMatch(t);
      if (m == null) continue;
      // The number is the last group that holds one (later groups may be the unit).
      for (var g = m.groupCount; g >= 1; g--) {
        final v = double.tryParse((m.group(g) ?? '').replaceAll(',', '.'));
        if (v != null) return v;
      }
    }
    return null;
  }

  /// Reads a nutrition facts panel (US "per serving" or EU "per 100 g").
  static NutritionRead parseNutrition(String raw) {
    var t = raw.toLowerCase().replaceAll('\r', '');
    // OCR often reads 0 as the letter o: "Og" -> "0g", "O.5g" -> "0.5g".
    t = t.replaceAllMapped(RegExp(r'(^|[\s:])o(?=[.,]?\d*\s*(g|mg)\b)'), (m) => '${m[1]}0');
    t = t.replaceAll(RegExp(r'[ \t]+'), ' ');
    const sep = r'\s*[:\-]?\s*';

    final kcal = _first(t, [
      r'calories' + sep + r'(\d{1,4})\b',
      _num + r'\s*kcal',
    ]);
    final kj = _first(t, [_num + r'\s*kj']);
    final fat = _first(t, [r'total fat' + sep + _num + r'\s*g', r'(?<![a-z] )\bfat' + sep + _num + r'\s*g']);
    final sat = _first(t, [r'(saturated fat|saturates|sat\.? fat)' + sep + _num + r'\s*g']);
    final sugars = _first(t, [
      r'total sugars?' + sep + _num + r'\s*g',
      r'(?<!added )\bsugars?' + sep + _num + r'\s*g',
    ]);
    final fiber = _first(t, [r'(dietary fiber|dietary fibre|fiber|fibre)' + sep + _num + r'\s*g']);
    final protein = _first(t, [r'proteins?' + sep + _num + r'\s*g']);
    final sodiumMg = _first(t, [r'sodium' + sep + _num + r'\s*mg']);
    final sodiumG = sodiumMg == null ? _first(t, [r'sodium' + sep + _num + r'\s*g\b']) : null;
    final saltG = _first(t, [r'\bsalt' + sep + _num + r'\s*g\b']);
    final servingG = _first(t, [
      r'serving size[^\n(]*\(\s*(about\s*)?' + _num + r'\s*(g|ml)\s*\)',
      r'serving size' + sep + _num + r'\s*(g|ml)\b',
      r'\(' + _num + r'\s*(g|ml)\)',
    ]);

    final per100 = !t.contains('serving size') &&
        RegExp(r'(per|/)\s*100\s*(g|ml)|100\s*(g|ml)').hasMatch(t);
    final sodium = sodiumMg != null ? sodiumMg / 1000 : sodiumG ?? (saltG != null ? saltG / 2.5 : null);

    return NutritionRead(
      per100g: per100,
      servingGrams: per100 ? null : servingG,
      values: {
        if (kcal != null) 'energy-kcal': kcal,
        if (kcal == null && kj != null) 'energy-kj': kj,
        if (fat != null) 'fat': fat,
        if (sat != null) 'saturated-fat': sat,
        if (sugars != null) 'sugars': sugars,
        if (fiber != null) 'fiber': fiber,
        if (protein != null) 'proteins': protein,
        if (sodium != null) 'sodium': sodium,
        if (sodium != null) 'salt': saltG ?? sodium * 2.5,
      },
    );
  }

  // ---------------- Product ----------------

  /// Builds a product from what was read. Nutrition values are per serving
  /// unless [nutrition] says per 100 g; per-serving values need the serving
  /// size in grams to be scored.
  static Product buildProduct({
    required String name,
    required String ingredients,
    String contains = '',
    NutritionRead? nutrition,
    double? servingGrams,
    String? productPhoto,
  }) {
    // Allergens and diet also come from the "Contains:" statement.
    final withContains = contains.trim().isEmpty ? ingredients : '$ingredients. Contains: $contains';
    final nutriments = <String, dynamic>{};
    final grams = servingGrams ?? nutrition?.servingGrams;
    final read = nutrition;
    if (read != null) {
      read.values.forEach((k, v) {
        if (read.per100g) {
          nutriments['${k}_100g'] = v;
        } else {
          nutriments['${k}_serving'] = v;
          if (grams != null && grams > 0) nutriments['${k}_100g'] = v * 100 / grams;
        }
      });
    }
    final data = <String, dynamic>{
      'code': '',
      'product_name': name.trim().isEmpty ? 'Photographed product' : name.trim(),
      'brands': '',
      'ingredients_text': ingredients,
      'nutriments': nutriments,
      if (grams != null && !(nutrition?.per100g ?? false)) 'serving_quantity': grams,
      if (grams != null && !(nutrition?.per100g ?? false)) 'serving_size': '${_fmt(grams)} g',
      'additives_tags': additiveTags(ingredients),
      'labels_tags': [if (RegExp(r'\borganic\b', caseSensitive: false).hasMatch(ingredients)) 'en:organic'],
      'categories_tags': <String>[],
      if (contains.trim().isNotEmpty) 'allergens_from_label': contains.trim(),
      'allergens_tags': allergenTags(withContains),
      'ingredients_analysis_tags': analysisTags(withContains),
      'source': 'photo',
      // Local file path of the product photo; ProductThumb shows it with Image.file.
      if (productPhoto != null) 'image_front_url': productPhoto,
    };
    return Product.fromOff(data);
  }

  static String _fmt(double v) => v == v.roundToDouble() ? v.toStringAsFixed(0) : v.toStringAsFixed(1);
}

/// Nutrition values read from a photo. Keys are Open Food Facts nutrient names
/// ("sugars", "saturated-fat", "sodium" in grams, "energy-kcal").
class NutritionRead {
  final bool per100g;
  final double? servingGrams;
  final Map<String, double> values;
  const NutritionRead({required this.per100g, this.servingGrams, required this.values});

  bool get isEmpty => values.isEmpty;
}
