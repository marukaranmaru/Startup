import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import '../models/product.dart';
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
  final String? savedGroup; // food_group column from the database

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
    this.savedGroup,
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
        savedGroup: r['food_group']?.toString(),
      );

  static String? _grade(dynamic g) {
    final s = g?.toString().toLowerCase() ?? '';
    return RegExp(r'^[a-e]$').hasMatch(s) ? s : null;
  }

  /// Broad food group used for the filter chips.
  String get group => savedGroup ?? foodGroup(categories, name);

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

enum CatalogSort { popular, healthiest, leastHealthy, recent }

/// Food groups shown in Food Explorer, in display order, with an icon name.
const foodGroups = <String>[
  'Drinks', 'Dairy', 'Cereals & breakfast', 'Bread & bakery', 'Sweets', 'Snacks',
  'Meat & fish', 'Fruit & veg', 'Sauces & spreads', 'Meals', 'Other',
];

/// Reads the shared product catalogue (scanned + imported foods) for Food Explorer.
/// Everything is filtered, sorted and paged by the database, so the app only ever
/// downloads one small page of list columns at a time.
class CatalogApi {
  static const pageSize = 30;
  static const _listColumns = 'barcode,name,brand,image_url,categories,score,nutriscore_grade,'
      'nova_group,scan_count,last_scanned_at,food_group,analysis:data->ingredients_analysis_tags';

  static SupabaseClient get _db => Supabase.instance.client;

  /// Which of [words] are primary (common) ingredients, i.e. not words a user
  /// added. Null when it can't be checked (offline, demo build, no Supabase), in
  /// which case callers treat every word as primary.
  static Future<Set<String>?> primaryWords(List<String> words) async {
    if (words.isEmpty) return <String>{};
    if (AppConfig.demo || !AppConfig.hasSupabase) return null;
    try {
      final rows = await _db
          .from('ingredients')
          .select('name')
          .eq('user_defined', false)
          .inFilter('name', words)
          .timeout(const Duration(seconds: 5));
      return {for (final r in rows as List) (r['name'] as String).toLowerCase()};
    } catch (_) {
      return null;
    }
  }

  /// Review status of each of a product's ingredients (label texts): 'approved',
  /// 'pending' (new, waiting for an admin; shown under New Ingredients) or
  /// 'rejected' (an admin cancelled it: not a real ingredient). Ingredients the
  /// database doesn't have yet are added as pending on the way. Null when it
  /// can't be checked (offline, demo build, no Supabase): everything shows as before.
  static Future<Map<String, String>?> ingredientReview(List<String> items) async {
    if (items.isEmpty) return <String, String>{};
    if (AppConfig.demo || !AppConfig.hasSupabase) return null;
    try {
      final rows = await _db
          .rpc('ingredient_review', params: {'p_items': items.take(300).toList()})
          .timeout(const Duration(seconds: 6));
      return {
        for (final r in rows as List) (r['item'] as String): (r['status'] as String? ?? 'approved'),
      };
    } catch (_) {
      return null;
    }
  }

  /// The New Ingredients system list: names waiting for an admin's review, newest
  /// first. Null when it can't be loaded (offline, demo build, no Supabase).
  static Future<List<String>?> pendingIngredients() async {
    if (AppConfig.demo || !AppConfig.hasSupabase) return null;
    try {
      final rows = await _db.rpc('pending_ingredient_names').timeout(const Duration(seconds: 6));
      return [for (final r in rows as List) (r['name'] ?? '').toString()].where((n) => n.isNotEmpty).toList();
    } catch (_) {
      return null;
    }
  }

  /// Admin: (new ingredients, product submissions) waiting for review. Null if not
  /// an admin or it can't be loaded.
  static Future<({int ingredients, int submissions})?> adminActionCounts() async {
    if (AppConfig.demo || !AppConfig.hasSupabase) return null;
    try {
      final r = Map<String, dynamic>.from(
          await _db.rpc('admin_action_counts').timeout(const Duration(seconds: 6)) as Map);
      return (
        ingredients: (r['ingredients'] as num?)?.toInt() ?? 0,
        submissions: (r['submissions'] as num?)?.toInt() ?? 0,
      );
    } catch (_) {
      return null;
    }
  }

  /// Whether the ingredients table already has an ingredient for this list word
  /// (its cleaned-up singular, e.g. "egg"). Null when it can't be checked
  /// (offline, demo build, no Supabase).
  static Future<bool?> ingredientExists(String matchKey) async {
    if (AppConfig.demo || !AppConfig.hasSupabase) return null;
    try {
      final rows = await _db
          .from('ingredients')
          .select('id')
          .eq('match_key', matchKey)
          .limit(1)
          .timeout(const Duration(seconds: 4));
      return (rows as List).isNotEmpty;
    } catch (_) {
      return null;
    }
  }

  /// One page of foods. [query] matches name, brand or category; [group] is a food group.
  static Future<List<CatalogItem>> page({
    String query = '',
    String? group,
    CatalogSort sort = CatalogSort.popular,
    int offset = 0,
    int limit = pageSize,
  }) async {
    if (AppConfig.demo) return _demoPage(query, group, sort, offset, limit);
    if (!AppConfig.hasSupabase) return [];
    var q = _db.from('products').select(_listColumns);
    final text = query.trim().toLowerCase().replaceAll(RegExp(r'[%_,()]'), ' ').trim();
    if (text.isNotEmpty) {
      if (RegExp(r'^\d{6,14}$').hasMatch(text)) {
        q = q.eq('barcode', text);
      } else {
        q = q.ilike('search_text', '%$text%');
      }
    }
    if (group != null) q = q.eq('food_group', group);
    final ordered = switch (sort) {
      CatalogSort.popular => q
          .order('scan_count', ascending: false)
          .order('score', ascending: false, nullsFirst: false),
      CatalogSort.healthiest => q.order('score', ascending: false, nullsFirst: false),
      CatalogSort.leastHealthy => q.order('score', ascending: true, nullsFirst: false),
      CatalogSort.recent => q
          .order('last_scanned_at', ascending: false, nullsFirst: false)
          .order('imported_at', ascending: false, nullsFirst: false),
    };
    final rows = await ordered.order('barcode').range(offset, offset + limit - 1);
    return rows.map<CatalogItem>((r) => CatalogItem.fromRow(Map<String, dynamic>.from(r))).toList();
  }

  /// Food groups with how many foods each has, biggest first.
  static Future<List<(String, int)>> groupCounts() async {
    if (AppConfig.demo) {
      final counts = <String, int>{};
      for (final i in _demo()) {
        counts[i.group] = (counts[i.group] ?? 0) + 1;
      }
      return counts.entries.map((e) => (e.key, e.value)).toList()..sort((a, b) => b.$2.compareTo(a.$2));
    }
    if (!AppConfig.hasSupabase) return [];
    final rows = await _db.rpc('food_group_counts') as List;
    return rows
        .map((r) => ((r['food_group'] ?? 'Other').toString(), (r['products'] as num?)?.toInt() ?? 0))
        .toList();
  }

  /// The full saved record for one food (nutrition, ingredients...), or null if we don't have it.
  static Future<Product?> product(String barcode) async {
    if (AppConfig.demo) return DemoData.product(barcode);
    if (!AppConfig.hasSupabase) return null;
    try {
      final row = await _db.from('products').select('data').eq('barcode', barcode).maybeSingle();
      final data = row?['data'];
      if (data is! Map) return null;
      final map = Map<String, dynamic>.from(data);
      map['code'] ??= barcode;
      return Product.fromOff(map);
    } catch (e) {
      debugPrint('Loading saved product failed: $e');
      return null;
    }
  }

  /// How long a saved product is trusted before it is refetched from Open Food Facts.
  static const refreshAfter = Duration(days: 30);

  /// A scanned barcode from our own table, with when it was last pulled from
  /// Open Food Facts. Null when we don't have it (or can't reach the database).
  static Future<({Product product, DateTime? lastFetched, bool userSubmitted})?> saved(
      String barcode) async {
    if (AppConfig.demo || !AppConfig.hasSupabase) return null;
    try {
      final row = await _db
          .from('products')
          .select('data,last_fetched_at,source')
          .eq('barcode', barcode)
          .maybeSingle()
          .timeout(const Duration(seconds: 5));
      final data = row?['data'];
      if (data is! Map) return null;
      final map = Map<String, dynamic>.from(data);
      map['code'] ??= barcode;
      return (
        product: Product.fromOff(map),
        lastFetched: DateTime.tryParse(row?['last_fetched_at']?.toString() ?? ''),
        userSubmitted: row?['source'] == 'user_submission',
      );
    } catch (e) {
      debugPrint('Loading saved product failed: $e');
      return null;
    }
  }

  /// True when a saved product is over [refreshAfter] old (or has no date).
  static bool isStale(DateTime? lastFetched) =>
      lastFetched == null || DateTime.now().difference(lastFetched) > refreshAfter;

  static List<CatalogItem> _demoPage(
      String query, String? group, CatalogSort sort, int offset, int limit) {
    final q = query.trim().toLowerCase();
    final list = _demo()
        .where((i) => group == null || i.group == group)
        .where((i) =>
            q.isEmpty ||
            '${i.name} ${i.brand} ${i.categoryLabel} ${i.barcode}'.toLowerCase().contains(q))
        .toList();
    switch (sort) {
      case CatalogSort.popular:
        list.sort((a, b) => b.scanCount.compareTo(a.scanCount));
      case CatalogSort.healthiest:
        list.sort((a, b) => b.score.compareTo(a.score));
      case CatalogSort.leastHealthy:
        list.sort((a, b) => a.score.compareTo(b.score));
      case CatalogSort.recent:
        list.sort((a, b) => (b.lastScanned ?? DateTime(2000)).compareTo(a.lastScanned ?? DateTime(2000)));
    }
    return list.skip(offset).take(limit).toList();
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
