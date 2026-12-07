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
  static const _headers = {'User-Agent': 'FoodScanner/0.1 (Flutter; github.com/marukaranmaru)'};

  /// Returns null when the barcode is not in the database.
  static Future<Product?> fetch(String barcode) async {
    if (AppConfig.demo) return DemoData.product(barcode);
    final uri = Uri.parse('$_base/api/v2/product/$barcode.json?fields=$_fields');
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
  static Future<List<(Product, int)>> alternatives(Product p, int currentScore) async {
    if (AppConfig.demo) {
      return DemoData.alternatives(p)
          .map((a) => (a, scoreProduct(a).score))
          .where((t) => t.$2 > currentScore)
          .toList();
    }
    final cats = p.categories.where((c) => c.startsWith('en:')).toList();
    if (cats.isEmpty) return [];
    final cat = cats.last; // most specific
    final uri = Uri.parse('$_base/api/v2/search').replace(queryParameters: {
      'categories_tags_en': cat.substring(3),
      'nutrition_grades_tags': 'a,b',
      'sort_by': 'popularity_key',
      'page_size': '24',
      'fields': _fields,
    });
    final res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 15));
    if (res.statusCode != 200) return [];
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final list = (body['products'] as List? ?? [])
        .map((e) => Product.fromOff(Map<String, dynamic>.from(e as Map)))
        .where((a) => a.code != p.code && a.name != 'Unknown product')
        .map((a) => (a, scoreProduct(a).score))
        .where((t) => t.$2 > currentScore)
        .toList()
      ..sort((a, b) => b.$2.compareTo(a.$2));
    return list.take(3).toList();
  }
}
