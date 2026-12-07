import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';
import '../models/product.dart';
import 'demo_data.dart';
import 'scoring.dart';

/// Open Food Facts lookups (free, no API key). https://world.openfoodfacts.org
class OffApi {
  static const _base = 'https://world.openfoodfacts.org';
  static const _fields =
      'code,product_name,product_name_en,brands,image_front_url,image_front_small_url,quantity,serving_size,serving_quantity,'
      'ingredients_text,ingredients_text_en,nutriments,additives_tags,labels_tags,'
      'categories_tags,allergens_tags,ingredients_analysis_tags';
  /// Extra details we keep in our own product catalogue (fetched for the scanned product only).
  static const _detailFields = '$_fields,nutriscore_grade,nova_group,ecoscore_grade,countries_tags,'
      'stores,origins,manufacturing_places,packaging_tags,traces_tags,image_ingredients_url,'
      'image_nutrition_url,last_modified_t,ingredients';

  /// Fields the bulk import (tool/import_off_test.dart) asks for.
  static const importFields = _detailFields;
  static const _headers = {'User-Agent': 'FoodScanner/0.1 (Flutter; github.com/marukaranmaru)'};

  /// Returns null when the barcode is not in the database.
  static Future<Product?> fetch(String barcode) async {
    if (AppConfig.demo) return DemoData.product(barcode);
    final uri = Uri.parse('$_base/api/v2/product/$barcode.json?fields=$_detailFields');
    final res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 15));
    if (res.statusCode == 404) return null;
    if (res.statusCode != 200) {
      throw Exception('Product lookup failed (${res.statusCode})');
    }
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    if (body['status'] != 1 || body['product'] == null) return null;
    final map = Map<String, dynamic>.from(body['product'] as Map);
    map['code'] ??= barcode;
    return Product.fromOff(map);
  }

  /// Healthier products from the same category, best first.
  ///
  /// Tries the most specific category first, preferring products sold in the US,
  /// then widens (any country, then the parent category) until it has enough.
  static Future<List<(Product, int)>> alternatives(Product p, int currentScore,
      {int want = 3}) async {
    if (AppConfig.demo) {
      return DemoData.alternatives(p)
          .map((a) => (a, scoreProduct(a).score))
          .where((t) => t.$2 > currentScore)
          .toList();
    }
    final cats = p.categories.where((c) => c.startsWith('en:')).toList();
    if (cats.isEmpty) return [];
    final specific = cats.last;
    final parent = cats.length > 1 ? cats[cats.length - 2] : null;
    final attempts = <(String, String?)>[
      (specific, 'en:united-states'),
      (specific, null),
      if (parent != null) (parent, 'en:united-states'),
    ];

    final found = <String, (Product, int)>{};
    for (final (cat, country) in attempts) {
      if (found.length >= want) break;
      for (final a in await _search(cat, country)) {
        if (a.code.isEmpty || a.code == p.code || a.name == 'Unknown product') continue;
        final s = scoreProduct(a);
        // Skip products without nutrition facts: their score is only a guess.
        if (!s.hasNutritionData || s.score <= currentScore) continue;
        found.putIfAbsent(a.code, () => (a, s.score));
      }
    }
    final list = found.values.toList()..sort((a, b) => b.$2.compareTo(a.$2));
    return list.take(want).toList();
  }

  static Future<List<Product>> _search(String category, String? country) async {
    final uri = Uri.parse('$_base/api/v2/search').replace(queryParameters: {
      'categories_tags': category,
      if (country != null) 'countries_tags': country,
      'nutrition_grades_tags': 'a|b|c',
      'sort_by': 'popularity_key',
      'page_size': '30',
      'fields': _fields,
    });
    try {
      final res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 15));
      if (res.statusCode != 200) return [];
      final body = jsonDecode(res.body) as Map<String, dynamic>;
      return (body['products'] as List? ?? [])
          .map((e) => Product.fromOff(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return [];
    }
  }
}
