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
    final ingredients =
        (p['ingredients_text_en'] ?? p['ingredients_text'] ?? '').toString().trim();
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

  /// Ingredient list split into readable items.
  List<String> get ingredientList {
    if (ingredientsText.isEmpty) return const [];
    final out = <String>[];
    var depth = 0;
    final buf = StringBuffer();
    for (final ch in ingredientsText.split('')) {
      if (ch == '(' || ch == '[') depth++;
      if (ch == ')' || ch == ']') depth = depth > 0 ? depth - 1 : 0;
      if ((ch == ',' || ch == ';') && depth == 0) {
        final s = buf.toString().trim();
        if (s.isNotEmpty) out.add(s);
        buf.clear();
      } else {
        buf.write(ch);
      }
    }
    final last = buf.toString().trim().replaceAll(RegExp(r'\.$'), '');
    if (last.isNotEmpty) out.add(last);
    return out.map((s) => s.replaceAll('_', '')).toList();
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
