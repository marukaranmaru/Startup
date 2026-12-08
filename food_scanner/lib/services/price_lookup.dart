import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';

/// An estimated price for a product, from prices people reported to
/// Open Prices (prices.openfoodfacts.org, free, no key). US dollars only.
class PriceEstimate {
  final double low, high, typical; // typical = median
  final int reports;
  final DateTime? latest;
  final String? latestStore;
  const PriceEstimate(this.low, this.high, this.typical, this.reports, this.latest, this.latestStore);

  String get range => low == high ? _usd(low) : '${_usd(low)} – ${_usd(high)}';
  static String _usd(double v) => '\$${v.toStringAsFixed(2)}';
  String get typicalText => _usd(typical);
}

/// A real shelf price at a Kroger-family store, from the `kroger-price` Supabase function.
class KrogerPrice {
  final double price;
  final double? promo; // sale price, when lower than the regular price
  final String size, description, storeName, storeCity, storeState;
  final bool exact; // true: matched by barcode; false: closest match by name
  final bool nearby; // false: no store near the ZIP, so a reference store was used
  const KrogerPrice({
    required this.price,
    required this.promo,
    required this.size,
    required this.description,
    required this.storeName,
    required this.storeCity,
    required this.storeState,
    required this.exact,
    required this.nearby,
  });

  String get priceText => '\$${price.toStringAsFixed(2)}';
  String? get promoText => promo == null ? null : '\$${promo!.toStringAsFixed(2)}';
  String get storeText => [storeName, [storeCity, storeState].where((s) => s.isNotEmpty).join(', ')]
      .where((s) => s.isNotEmpty)
      .join(' · ');
}

/// A shop to compare prices at: opens the shop's search for the product.
class PriceLink {
  final String shop;
  final Uri url;
  const PriceLink(this.shop, this.url);
}

class PriceLookup {
  static const _headers = {'User-Agent': 'FoodScanner/0.1 (Flutter; github.com/marukaranmaru)'};
  static final _cache = <String, PriceEstimate?>{};

  /// Prices reported for [barcode] in the last two years, in USD. Null when none.
  static Future<PriceEstimate?> estimate(String barcode) async {
    if (barcode.isEmpty || AppConfig.demo) return null;
    if (_cache.containsKey(barcode)) return _cache[barcode];
    final uri = Uri.https('prices.openfoodfacts.org', '/api/v1/prices', {
      'product_code': barcode,
      'currency': 'USD',
      'order_by': '-date',
      'size': '50',
    });
    try {
      final res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 10));
      if (res.statusCode != 200) return null;
      final items = (jsonDecode(res.body)['items'] as List?) ?? const [];
      final cutoff = DateTime.now().subtract(const Duration(days: 730));
      final prices = <double>[];
      DateTime? latest;
      String? store;
      for (final it in items) {
        final m = it as Map;
        if ((m['currency'] ?? 'USD') != 'USD') continue;
        final v = (m['price'] as num?)?.toDouble();
        if (v == null || v <= 0) continue;
        final d = DateTime.tryParse((m['date'] ?? '').toString());
        if (d != null && d.isBefore(cutoff)) continue;
        prices.add(v);
        if (latest == null && d != null) {
          latest = d;
          final loc = m['location'];
          if (loc is Map) store = (loc['osm_name'] ?? loc['osm_brand'])?.toString();
        }
      }
      if (prices.isEmpty) return _cache[barcode] = null;
      prices.sort();
      // Drop the cheapest and dearest 10% when there are enough reports (sales, typos).
      final cut = prices.length >= 10 ? (prices.length * 0.1).floor() : 0;
      final p = prices.sublist(cut, prices.length - cut);
      final median = p.length.isOdd ? p[p.length ~/ 2] : (p[p.length ~/ 2 - 1] + p[p.length ~/ 2]) / 2;
      return _cache[barcode] =
          PriceEstimate(p.first, p.last, median, prices.length, latest, store);
    } catch (_) {
      return null;
    }
  }

  static const _zipKey = 'price_zip';
  static final _krogerCache = <String, KrogerPrice?>{};

  /// The ZIP code used for Kroger prices ('' when not set).
  static Future<String> zip() async {
    try {
      return (await SharedPreferences.getInstance()).getString(_zipKey) ?? '';
    } catch (_) {
      return '';
    }
  }

  static Future<void> setZip(String zip) async {
    _krogerCache.clear();
    try {
      final prefs = await SharedPreferences.getInstance();
      zip.isEmpty ? await prefs.remove(_zipKey) : await prefs.setString(_zipKey, zip);
    } catch (_) {}
  }

  /// Kroger shelf price for the product, via the `kroger-price` Supabase function
  /// (which holds the Kroger API keys). Null when not set up, not found, or offline.
  static Future<KrogerPrice?> kroger({required String barcode, required String name, required String brand}) async {
    if (!AppConfig.hasSupabase) return null;
    final z = await zip();
    final key = '$barcode|$z';
    if (_krogerCache.containsKey(key)) return _krogerCache[key];
    try {
      final res = await Supabase.instance.client.functions
          .invoke('kroger-price', body: {'barcode': barcode, 'name': name, 'brand': brand, 'zip': z})
          .timeout(const Duration(seconds: 15));
      final d = res.data;
      if (d is! Map || d['status'] != 'ok') {
        // Don't cache failures, so a later scan can try again.
        if (d is Map && (d['status'] == 'not_found' || d['status'] == 'not_configured')) _krogerCache[key] = null;
        return null;
      }
      final st = (d['store'] as Map?) ?? const {};
      return _krogerCache[key] = KrogerPrice(
        price: (d['price'] as num).toDouble(),
        promo: (d['promo'] as num?)?.toDouble(),
        size: (d['size'] ?? '').toString(),
        description: (d['description'] ?? '').toString(),
        storeName: (st['name'] ?? '').toString(),
        storeCity: (st['city'] ?? '').toString(),
        storeState: (st['state'] ?? '').toString(),
        exact: d['match'] == 'barcode',
        nearby: d['nearby'] == true,
      );
    } catch (_) {
      return null;
    }
  }

  /// Search links at big US shops, by product name and brand (barcode when no name).
  static List<PriceLink> links({required String name, required String brand, required String barcode}) {
    final q = [brand, name].where((s) => s.trim().isNotEmpty).join(' ').trim();
    final query = q.isEmpty ? barcode : q;
    return [
      PriceLink('Google Shopping', Uri.https('www.google.com', '/search', {'tbm': 'shop', 'q': query})),
      PriceLink('Walmart', Uri.https('www.walmart.com', '/search', {'q': query})),
      PriceLink('Target', Uri.https('www.target.com', '/s', {'searchTerm': query})),
      PriceLink('Amazon', Uri.https('www.amazon.com', '/s', {'k': query})),
      PriceLink('Kroger', Uri.https('www.kroger.com', '/search', {'query': query})),
      PriceLink('Instacart', Uri.https('www.instacart.com', '/store/s', {'k': query})),
    ];
  }
}
