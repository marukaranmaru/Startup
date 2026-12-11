/// A food product as returned by Open Food Facts (only the fields we use).
class Product {
  final String code;
  final String name;
  final String brand;
  final String? imageUrl;
  final String? quantity;
  final String? servingSize; // label text, e.g. "1 bar (40 g)"
  final double? servingQuantity; // grams or ml in one serving
  final String ingredientsText;
  final Map<String, dynamic> nutriments;
  final List<String> additives; // e.g. ["en:e330", "en:e250"]
  final List<String> labels; // e.g. ["en:organic"]
  final List<String> categories; // e.g. ["en:beverages", ...]
  final List<String> allergens; // e.g. ["en:milk"]
  final List<String> analysis; // ingredients_analysis_tags, e.g. ["en:non-vegan"]
  /// The Open Food Facts record exactly as received (saved to our product catalogue).
  final Map<String, dynamic> raw;

  const Product({
    required this.code,
    required this.name,
    required this.brand,
    this.imageUrl,
    this.quantity,
    this.servingSize,
    this.servingQuantity,
    required this.ingredientsText,
    required this.nutriments,
    required this.additives,
    required this.labels,
    required this.categories,
    required this.allergens,
    required this.analysis,
    this.raw = const {},
  });

  static List<String> _tags(dynamic v) =>
      v is List ? v.map((e) => e.toString()).toList() : <String>[];

  static double? _num(dynamic v) {
    if (v == null) return null;
    if (v is num) return v.toDouble();
    return double.tryParse(v.toString().trim().replaceAll(',', '.'));
  }

  static String? _str(dynamic v) {
    final s = v?.toString().trim() ?? '';
    return s.isEmpty ? null : s;
  }

  factory Product.fromOff(Map<String, dynamic> p) {
    String name = (p['product_name_en'] ?? p['product_name'] ?? '').toString().trim();
    if (name.isEmpty) name = 'Unknown product';
    final ingredients = _ingredientsText(p);
    final brands = (p['brands'] ?? '').toString().split(',').first.trim();
    return Product(
      code: (p['code'] ?? '').toString(),
      name: name,
      brand: brands,
      imageUrl: (p['image_front_url'] ?? p['image_front_small_url'] ?? p['image_url'])?.toString(),
      quantity: p['quantity']?.toString(),
      servingSize: _str(p['serving_size']),
      servingQuantity: _num(p['serving_quantity']),
      ingredientsText: ingredients,
      nutriments: (p['nutriments'] is Map)
          ? Map<String, dynamic>.from(p['nutriments'] as Map)
          : <String, dynamic>{},
      additives: _tags(p['additives_tags']),
      labels: _tags(p['labels_tags']),
      categories: _tags(p['categories_tags']),
      allergens: _tags(p['allergens_tags']),
      analysis: _tags(p['ingredients_analysis_tags']),
      raw: p,
    );
  }

  /// The ingredients text: English first, else the main text, else any other
  /// language, else rebuilt from Open Food Facts' parsed `ingredients` list.
  /// (An empty English field must not hide a filled-in main one.)
  static String _ingredientsText(Map<String, dynamic> p) {
    String s(dynamic v) => v?.toString().trim() ?? '';
    for (final k in ['ingredients_text_en', 'ingredients_text']) {
      if (s(p[k]).isNotEmpty) return s(p[k]);
    }
    for (final e in p.entries) {
      if (e.key.startsWith('ingredients_text_') && !e.key.contains('debug') && !e.key.contains('allergens') && s(e.value).isNotEmpty) {
        return s(e.value);
      }
    }
    final list = p['ingredients'];
    if (list is List) {
      final names = [
        for (final i in list)
          if (i is Map && s(i['text']).isNotEmpty) s(i['text']),
      ];
      if (names.isNotEmpty) return names.join(', ');
    }
    return '';
  }

  /// Value per 100 g / 100 ml, or null when Open Food Facts does not have it.
  double? per100(String key) => _num(nutriments['${key}_100g']);

  /// Value for one serving (what US nutrition labels show), or null when unknown.
  /// Uses Open Food Facts' own per-serving figure, else scales the per-100 value
  /// by the serving size in grams/ml.
  double? perServing(String key) {
    final direct = _num(nutriments['${key}_serving']);
    if (direct != null) return direct;
    final base = per100(key);
    final q = servingQuantity;
    if (base == null || q == null || q <= 0) return null;
    return base * q / 100;
  }

  bool get hasServing =>
      (servingQuantity != null && servingQuantity! > 0) ||
      nutriments.keys.any((k) => k.endsWith('_serving'));

  bool get isBeverage =>
      categories.contains('en:beverages') &&
      !categories.contains('en:plant-milks') &&
      !categories.contains('en:dairies');

  bool get isWater => categories.contains('en:waters');

  bool get isOrganic =>
      labels.any((l) => l == 'en:organic' || l == 'en:eu-organic' || l == 'en:usda-organic');

  /// Ingredient list split into readable items, one per ingredient.
  List<String> get ingredientList => splitIngredients(ingredientsText);

  /// Allergens the label declares ("Contains: eggs, milk" or Open Food Facts'
  /// allergen tags) that the ingredient list itself does not name, e.g.
  /// "Eggs (allergen)". Shown with the ingredients so they land in the user's lists.
  List<String> get allergenItems {
    final text = ingredientsText.toLowerCase();
    final out = <String>[];
    for (final tag in allergens) {
      final a = allergenNames[tag] ??
          (tag.contains(':') ? tag.substring(tag.indexOf(':') + 1) : tag).replaceAll('-', ' ');
      if (a.isEmpty) continue;
      final word = a.toLowerCase().replaceAll(RegExp(r's$'), '');
      if (RegExp('(?<![a-z])${RegExp.escape(word)}(s|es)?(?![a-z])').hasMatch(text)) continue;
      final item = '${a[0].toUpperCase()}${a.substring(1)} (allergen)';
      if (!out.contains(item)) out.add(item);
    }
    return out;
  }

  /// The label's "Contains:" statement: as read from the photo ("eggs, milk"),
  /// else Open Food Facts' raw `allergens` text, else the allergen tag names.
  String get containsText {
    final label = (raw['allergens_from_label'] ?? '').toString().trim();
    if (label.isNotEmpty) return label;
    final names = [
      for (final tag in allergens)
        allergenNames[tag] ?? (tag.contains(':') ? tag.substring(tag.indexOf(':') + 1) : tag).replaceAll('-', ' ')
    ].where((a) => a.isNotEmpty).toSet();
    return names.join(', ');
  }

  /// Where [containsText] came from, for the raw Contains card.
  String get containsSource =>
      (raw['allergens_from_label'] ?? '').toString().trim().isNotEmpty ? 'As read from the label' : 'From the product data';

  /// [containsText] split into items (same splitting as the ingredients), for the
  /// Contains section, sorted into the user's lists like the ingredients.
  List<String> get containsList => splitIngredients(containsText)
      // "milk and soy" / "milk & soy" are two allergens.
      .expand((a) => a.split(RegExp(r'\s+(?:and|&)\s+|\s*&\s*', caseSensitive: false)))
      .map((a) => a.trim())
      .map((a) => a.isEmpty ? a : '${a[0].toUpperCase()}${a.substring(1)}')
      .where((a) => a.isNotEmpty)
      .toList();

  /// Ingredients plus declared allergens: what gets sorted into the user's lists.
  List<String> get listItems => [...ingredientList, ...allergenItems];

  static const allergenNames = <String, String>{
    'en:milk': 'Milk',
    'en:eggs': 'Eggs',
    'en:gluten': 'Wheat',
    'en:soybeans': 'Soy',
    'en:peanuts': 'Peanuts',
    'en:nuts': 'Tree nuts',
    'en:fish': 'Fish',
    'en:crustaceans': 'Shellfish',
    'en:molluscs': 'Shellfish',
    'en:sesame-seeds': 'Sesame',
    'en:mustard': 'Mustard',
    'en:celery': 'Celery',
    'en:lupin': 'Lupin',
    'en:sulphur-dioxide-and-sulphites': 'Sulphites',
  };

  /// Splits an ingredients text at its commas and semicolons. Short brackets
  /// stay with their ingredient ("Enriched flour (wheat flour, niacin)"), but a
  /// long sub-list ("Frosting (sugar, palm oil, water, corn syrup, ...)") or a
  /// bracket that never closes (common in photos) is split into its own
  /// ingredients too, so a whole list never ends up as one piece.
  static List<String> splitIngredients(String text) {
    var t = text.replaceAll('_', '').replaceAll(RegExp(r'\s+'), ' ').trim();
    t = t.replaceFirst(RegExp(r'^ingredients?\s*[:;.]?\s*', caseSensitive: false), '');
    if (t.isEmpty) return const [];
    final out = <String>[];
    for (final piece in _topLevel(t)) {
      out.addAll(_expand(piece));
    }
    return out.where((s) => s.isNotEmpty).toList();
  }

  static const _open = '([{';
  static const _close = ')]}';

  /// Splits at commas/semicolons outside brackets.
  static List<String> _topLevel(String t) {
    final out = <String>[];
    var depth = 0;
    final buf = StringBuffer();
    for (final ch in t.split('')) {
      if (_open.contains(ch)) depth++;
      if (_close.contains(ch)) depth = depth > 0 ? depth - 1 : 0;
      if ((ch == ',' || ch == ';') && depth == 0) {
        out.add(buf.toString());
        buf.clear();
      } else {
        buf.write(ch);
      }
    }
    out.add(buf.toString());
    return out;
  }

  static String _tidy(String s) {
    var x = s.trim();
    x = x.replaceAll(RegExp(r'^[\s:;.,*]+|[\s:;.,*]+$'), '');
    // "contains 2% or less of: salt" -> "salt"
    x = x.replaceFirst(
        RegExp(r'^(and\s+)?(contains\s+)?(less than\s+\d+(\.\d+)?\s*%|\d+(\.\d+)?\s*%\s+or\s+less)\s+(of\s*)?(each\s+of\s*)?(the\s+following\s*)?[:\s]*',
            caseSensitive: false),
        '');
    x = x.replaceFirst(RegExp(r'^and\s+', caseSensitive: false), '');
    return x.trim();
  }

  static List<String> _expand(String piece) {
    final p = _tidy(piece);
    if (p.isEmpty) return const [];
    var openAt = -1;
    for (var i = 0; i < p.length; i++) {
      if (_open.contains(p[i])) {
        openAt = i;
        break;
      }
    }
    if (openAt < 0) return [p];
    var depth = 0;
    var closeAt = -1;
    for (var i = openAt; i < p.length; i++) {
      if (_open.contains(p[i])) depth++;
      if (_close.contains(p[i])) {
        depth--;
        if (depth == 0) {
          closeAt = i;
          break;
        }
      }
    }
    final inner = p.substring(openAt + 1, closeAt < 0 ? p.length : closeAt);
    final innerParts = splitIngredients(inner);
    final unclosed = closeAt < 0;
    if (!unclosed && innerParts.length <= 3) return [p];
    final head = _tidy(p.substring(0, openAt));
    final tail = unclosed ? '' : p.substring(closeAt + 1);
    return [
      if (head.isNotEmpty) head,
      ...innerParts,
      if (tail.trim().isNotEmpty) ...splitIngredients(tail),
    ];
  }
}

/// One saved scan in the history list.
class ScanEntry {
  final String barcode;
  final String productName;
  final String brand;
  final String? imageUrl;
  final int score;
  final DateTime scannedAt;

  const ScanEntry({
    required this.barcode,
    required this.productName,
    required this.brand,
    this.imageUrl,
    required this.score,
    required this.scannedAt,
  });

  factory ScanEntry.fromRow(Map<String, dynamic> r) => ScanEntry(
        barcode: r['barcode'].toString(),
        productName: (r['product_name'] ?? '').toString(),
        brand: (r['brand'] ?? '').toString(),
        imageUrl: r['image_url']?.toString(),
        score: (r['score'] as num?)?.toInt() ?? 0,
        scannedAt: DateTime.tryParse(r['scanned_at']?.toString() ?? '') ?? DateTime.now(),
      );

  /// For the on-phone guest history.
  Map<String, dynamic> toJson() => {
        'barcode': barcode,
        'product_name': productName,
        'brand': brand,
        'image_url': imageUrl,
        'score': score,
        'scanned_at': scannedAt.toUtc().toIso8601String(),
      };

  Map<String, dynamic> toRow(String userId) => {
        'user_id': userId,
        'barcode': barcode,
        'product_name': productName,
        'brand': brand,
        'image_url': imageUrl,
        'score': score,
        'scanned_at': scannedAt.toUtc().toIso8601String(),
      };
}

/// Diet and allergy preferences saved on the profile.
class DietPrefs {
  static const options = <String, String>{
    'vegetarian': 'Vegetarian',
    'vegan': 'Vegan',
    'palm_oil_free': 'No palm oil',
    'no_gluten': 'Avoid gluten',
    'no_milk': 'Avoid milk',
    'no_eggs': 'Avoid eggs',
    'no_nuts': 'Avoid tree nuts',
    'no_peanuts': 'Avoid peanuts',
    'no_soy': 'Avoid soy',
  };
}
