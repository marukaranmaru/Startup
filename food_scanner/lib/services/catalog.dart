import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import 'demo_data.dart';
import 'scoring.dart';

/// One product from the shared catalogue (everything anyone has scanned).
class CatalogItem {
  final String barcode;
  final String name;
  final String brand;
  final String? imageUrl;
  final List<String> categories; // Open Food Facts tags, broad to specific
  final int score;
  final String? nutriScore; // a..e
  final int? nova; // 1..4 (4 = ultra-processed)
  final int scanCount;
  final DateTime? lastScanned;
  final List<String> analysis; // e.g. en:vegan, en:non-vegetarian, en:palm-oil

  const CatalogItem({
    required this.barcode,
    required this.name,
    required this.brand,
    this.imageUrl,
    required this.categories,
    required this.score,
    this.nutriScore,
    this.nova,
    required this.scanCount,
    this.lastScanned,
    required this.analysis,
  });

  static List<String> _list(dynamic v) =>
      v is List ? v.map((e) => e.toString()).toList() : const <String>[];

  factory CatalogItem.fromRow(Map<String, dynamic> r) => CatalogItem(
        barcode: r['barcode'].toString(),
        name: (r['name'] ?? '').toString().trim().isEmpty ? 'Unknown product' : r['name'].toString(),
        brand: (r['brand'] ?? '').toString(),
        imageUrl: r['image_url']?.toString(),
        categories: _list(r['categories']),
        score: (r['score'] as num?)?.toInt() ?? 0,
        nutriScore: _grade(r['nutriscore_grade']),
        nova: (r['nova_group'] as num?)?.toInt(),
        scanCount: (r['scan_count'] as num?)?.toInt() ?? 1,
        lastScanned: DateTime.tryParse(r['last_scanned_at']?.toString() ?? ''),
        analysis: _list(r['analysis']),
      );

  static String? _grade(dynamic g) {
    final s = g?.toString().toLowerCase() ?? '';
    return RegExp(r'^[a-e]$').hasMatch(s) ? s : null;
  }

  /// Broad food group used for the filter chips.
  String get group => foodGroup(categories, name);

  /// Most specific category in plain words, e.g. "Breakfast cereals".
  String get categoryLabel {
    final en = categories.where((c) => c.startsWith('en:')).toList();
    if (en.isEmpty) return group;
    final t = en.last.substring(3).replaceAll('-', ' ');
    return t.isEmpty ? group : t[0].toUpperCase() + t.substring(1);
  }

  /// "Vegan", "Vegetarian", "Non-vegetarian" or null when unknown.
  String? get diet {
    if (analysis.contains('en:vegan')) return 'Vegan';
    if (analysis.contains('en:vegetarian')) return 'Vegetarian';
    if (analysis.contains('en:non-vegetarian')) return 'Non-vegetarian';
    return null;
  }

  bool get hasPalmOil => analysis.contains('en:palm-oil');
}

/// Groups products into a handful of shelves from their Open Food Facts categories.
String foodGroup(List<String> tags, [String name = '']) {
  final t = '${tags.join(' ')} ${name.toLowerCase()}';
  bool has(String pattern) => RegExp(pattern).hasMatch(t);
  if (has(r'waters\b|sodas|soft-drinks|juices|beverages|coffees|teas\b|drinks')) return 'Drinks';
  if (has(r'dairies|milks|yogurts|cheeses|butters\b|creams\b')) return 'Dairy';
  if (has(r'breakfast-cereals|cereals|oats|granola|mueslis')) return 'Cereals & breakfast';
  if (has(r'breads|bakery|biscuits|crackers|cakes|pastries')) return 'Bread & bakery';
  if (has(r'chocolates|candies|confectioner|sweet-spreads|desserts|ice-creams|sweets')) return 'Sweets';
  if (has(r'chips|crisps|snacks|bars\b|nuts\b|popcorn')) return 'Snacks';
  if (has(r'meats|hams|sausages|poultry|fishes|seafood')) return 'Meat & fish';
  if (has(r'fruits|vegetables|legumes|salads')) return 'Fruit & veg';
  if (has(r'sauces|condiments|dressings|spreads|oils\b|spices')) return 'Sauces & spreads';
  if (has(r'meals|pizzas|soups|pastas|rices|noodles|frozen')) return 'Meals';
  return 'Other';
}

/// Reads the shared product catalogue for the "Food Explorer" page.
class CatalogApi {
  /// Most-scanned products first. Loads up to [limit] rows in one small request
  /// (only the list columns, not the full Open Food Facts record).
  static Future<List<CatalogItem>> load({int limit = 500}) async {
    if (AppConfig.demo) return _demo();
    if (!AppConfig.hasSupabase) return [];
    try {
      final rows = await Supabase.instance.client
          .from('products')
          .select('barcode,name,brand,image_url,categories,score,nutriscore_grade,nova_group,'
              'scan_count,last_scanned_at,analysis:data->ingredients_analysis_tags')
          .order('scan_count', ascending: false)
          .order('last_scanned_at', ascending: false)
          .limit(limit);
      return rows.map<CatalogItem>((r) => CatalogItem.fromRow(Map<String, dynamic>.from(r))).toList();
    } catch (e) {
      debugPrint('Loading Food Explorer failed: $e');
      rethrow;
    }
  }

  static List<CatalogItem> _demo() {
    final now = DateTime.now();
    var i = 0;
    return [
      for (final code in DemoData.codes)
        () {
          final p = DemoData.product(code)!;
          i++;
          return CatalogItem(
            barcode: p.code,
            name: p.name,
            brand: p.brand,
            imageUrl: p.imageUrl,
            categories: p.categories,
            score: scoreProduct(p).score,
            nutriScore: null,
            nova: null,
            scanCount: 20 - i * 2,
            lastScanned: now.subtract(Duration(hours: i)),
            analysis: p.analysis,
          );
        }(),
    ];
  }
}
