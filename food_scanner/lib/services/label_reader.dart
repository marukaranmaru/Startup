import '../models/product.dart';
import 'additives.dart';

/// Turns text read from a photo of a food package (ingredients list and,
/// optionally, the nutrition facts panel) into a [Product] the app can score.
/// Pure Dart, so it can be unit-tested without a phone.
class LabelReader {
  // ---------------- Ingredients ----------------

  /// The ingredients part of the text read from the photo, and nothing else
  /// (Dec 2026: other label text was getting parsed as ingredients).
  ///
  /// 1. Starts after the "Ingredients:" heading when there is one.
  /// 2. Stops at the first other part of the label: allergen statement, Nutrition
  ///    Facts / serving / calories / % Daily Value, net weight, distributor or maker,
  ///    storage, directions, warnings, websites, phone numbers, barcodes, claims.
  /// 3. Stops at the end of the list: a full stop followed by a sentence that isn't
  ///    part of a list (no commas), e.g. "Sugar, salt. Great with milk!".
  /// 4. Without a heading, only the lines that look like an ingredient list are
  ///    kept: lines with nutrition amounts, weights, addresses, links or other
  ///    label text are dropped.
  static String extractIngredients(String raw) {
    var t = raw.replaceAll('\r', '');
    t = t.replaceAll(RegExp(r'-\n'), ''); // word split over two lines
    final start = RegExp(r'ingred[il1]ents?\s*[:;.]?', caseSensitive: false).firstMatch(t);
    if (start != null) {
      t = t.substring(start.end);
    } else {
      t = t.split('\n').where((l) => !_otherLabelLine(l)).join('\n');
    }
    final end = _otherLabelText.firstMatch(t);
    if (end != null) t = t.substring(0, end.start);
    t = t.replaceAll(RegExp(r'\s+'), ' ').trim();
    t = _endOfList(t);
    return t.replaceAll(RegExp(r'^[\s:;.,]+|[\s;,]+$'), '');
  }

  /// Where the ingredients end and other label text begins.
  static final _otherLabelText = RegExp(
    r'(\bcontains\s*:|\bcontains\s+(milk|wheat|soy|eggs?|peanuts?|tree nuts?|almonds?|fish|shellfish|sesame)\b'
    r'|\bmay contain\b|\ballergen|\ballergy advice\b|\bfree from\b'
    r'|\bdistributed (by|for)\b|\bdist\.? by\b|\bmanufactured (by|for|in)\b|\bmfd\.? (by|for)\b'
    r'|\bproduced (by|in|for)\b|\bpacked (by|in|for)\b|\bmade (by|in)\b|\bproduct of\b|\bimported by\b'
    r'|\bnutrition facts\b|\bnutrition information\b|\bserving size\b|\bservings per\b|\bamount per serving\b'
    r'|\bcalories\b|%\s*daily value|\bdaily value\b|\btotal fat\b|\bcholesterol\b'
    r'|\bnet\.? (wt|weight|contents)\b|\bnet\s+\d'
    r'|\bkeep refrigerated\b|\brefrigerate after\b|\bstore in\b|\bstore at\b|\bbest (before|by)\b|\buse by\b'
    r'|\bdirections\b|\bpreparation\b|\bcooking instructions\b|\bwarning\b|\bcaution\b'
    r'|\bquestions\b|\bcomments\b|\bcall us\b|\bvisit us\b|\bwww\.|https?://|\.com\b'
    r'|\b1[-\s.]?800\b|\b\d{3}[-.\s]\d{3}[-.\s]\d{4}\b'
    r'|\bkosher\b|\bcertified\b|\bnon[- ]gmo project\b|\bgluten[- ]free\b|\brecycl)',
    caseSensitive: false,
  );

  /// A line that is clearly not part of an ingredient list (used when the photo
  /// has no "Ingredients:" heading).
  static bool _otherLabelLine(String line) {
    final l = line.trim();
    if (l.isEmpty) return true;
    if (_otherLabelText.hasMatch(l)) return true;
    // Nutrition amounts like "Sodium 230mg 10%", "Protein 3g".
    if (RegExp(r'\d+(\.\d+)?\s*(mg|mcg|g|kcal|kj|%)\b', caseSensitive: false).hasMatch(l) &&
        !l.contains(',')) {
      return true;
    }
    // Only numbers / codes (barcode, lot, dates).
    if (!RegExp(r'[a-zA-Z]{3,}').hasMatch(l)) return true;
    // Address with a US ZIP code.
    if (RegExp(r'\b[A-Z]{2}\s+\d{5}(-\d{4})?\b').hasMatch(l)) return true;
    return false;
  }

  /// Cuts the list at its last full stop when a non-list sentence follows,
  /// e.g. "sugar, salt. Delicious with milk" -> "sugar, salt". Keeps "Contains 2%
  /// or less of: ..." and short items ("Salt. Vitamin D3.").
  static String _endOfList(String t) {
    final parts = t.split(RegExp(r'\.\s+(?=[A-Z])'));
    if (parts.length < 2) return t;
    final kept = <String>[parts.first];
    for (final p in parts.skip(1)) {
      final words = p.trim().split(RegExp(r'\s+')).length;
      final listy = p.contains(',') || p.contains(';') || RegExp(r'\bless than\b|\bor less of\b', caseSensitive: false).hasMatch(p);
      if (!listy && words > 4) break;
      kept.add(p);
    }
    return kept.join('. ');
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
