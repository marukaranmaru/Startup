import 'dart:convert';

import 'package:flutter/foundation.dart';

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

/// One store's offer from Google Shopping (via the `store-prices` Supabase function, SerpApi).
class StoreOffer {
  final String store, title, link;
  final double price;
  final double? oldPrice;
  final String? thumbnail, delivery;
  final bool? sizeMatch; // true same size, false different size, null can't tell
  const StoreOffer({
    required this.store,
    required this.title,
    required this.link,
    required this.price,
    this.oldPrice,
    this.thumbnail,
    this.delivery,
    this.sizeMatch,
  });

  String get priceText => '\$${price.toStringAsFixed(2)}';
  String? get oldPriceText => oldPrice == null ? null : '\$${oldPrice!.toStringAsFixed(2)}';

  /// How well this result's title matches the scanned product (higher is better), see [relevanceOf].
  double relevance(String name, String brand) => relevanceOf(title, sizeMatch, name: name, brand: brand);

  factory StoreOffer.fromJson(Map m) => StoreOffer(
        store: (m['store'] ?? '').toString(),
        title: (m['title'] ?? '').toString(),
        link: (m['link'] ?? '').toString(),
        price: (m['price'] as num).toDouble(),
        oldPrice: (m['old_price'] as num?)?.toDouble(),
        thumbnail: m['thumbnail']?.toString(),
        delivery: (m['delivery']?.toString() ?? '').isEmpty ? null : m['delivery'].toString(),
        sizeMatch: m['size_match'] as bool?,
      );
}

const _stopWords = {
  'the', 'and', 'with', 'for', 'of', 'in', 'a', 'an', 'oz', 'fl', 'lb', 'lbs', 'ct', 'count', 'pack',
  'g', 'kg', 'ml', 'l', 'gal', 'size', 'each', 'value',
};

List<String> _words(String s) => s
    .toLowerCase()
    .replaceAll('&', ' and ')
    .split(RegExp(r'[^a-z0-9]+'))
    .where((w) => w.length >= 2 && !_stopWords.contains(w) && !RegExp(r'^\d+(\.\d+)?$').hasMatch(w))
    .toList();

bool _hasWord(Set<String> title, String w) =>
    title.contains(w) ||
    title.any((t) => t.length >= 4 && w.length >= 4 && (t.startsWith(w) || w.startsWith(t))); // plural/singular

/// Relevance of a Google Shopping result to the scanned product, from its title:
///   share of the product's name words found in the title (0..1)
///   + 0.3 when every brand word is in the title, - 0.3 when none is
///   + 0.2 when the size matches, - 0.2 when it's a different size.
/// Results are listed best match first; price breaks ties between equally good matches.
double relevanceOf(String title, bool? sizeMatch, {required String name, required String brand}) {
  final t = _words(title).toSet();
  final b = _words(brand);
  final n = _words(name).where((w) => !b.contains(w)).toList();
  var score = n.isEmpty ? 0.5 : n.where((w) => _hasWord(t, w)).length / n.length;
  if (b.isNotEmpty) {
    final found = b.where((w) => _hasWord(t, w)).length;
    if (found == b.length) {
      score += 0.3;
    } else if (found == 0) {
      score -= 0.3;
    }
  }
  if (sizeMatch == true) score += 0.2;
  if (sizeMatch == false) score -= 0.2;
  return score;
}

/// Sorts offers best match first ([relevanceOf], in steps of 0.1 so near-equal matches
/// count as equal), then cheapest first.
List<StoreOffer> sortByRelevance(List<StoreOffer> offers, {required String name, required String brand}) {
  final r = {for (final o in offers) o: (o.relevance(name, brand) * 10).round()};
  return [...offers]..sort((a, b) {
      final c = r[b]!.compareTo(r[a]!);
      return c != 0 ? c : a.price.compareTo(b.price);
    });
}

/// The answer from the `store-prices` function.
class StorePrices {
  /// ok, none (nothing saved yet), not_configured, quota (free searches used up), failed.
  final String status;
  final List<StoreOffer> offers;
  final DateTime? fetchedAt;
  final String query;
  final bool cached;
  const StorePrices(this.status, {this.offers = const [], this.fetchedAt, this.query = '', this.cached = false});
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

  /// Prices across stores from Google Shopping, via the `store-prices` Supabase function.
  /// [cacheOnly] only returns results already saved (free); otherwise it may spend one of the
  /// month's free SerpApi searches. [refresh] searches again even when saved results are fresh.
  static Future<StorePrices> stores({
    required String barcode,
    required String name,
    required String brand,
    String? quantity,
    bool cacheOnly = false,
    bool refresh = false,
  }) async {
    if (!AppConfig.hasSupabase || barcode.isEmpty) return const StorePrices('not_configured');
    try {
      final res = await Supabase.instance.client.functions.invoke('store-prices', body: {
        'barcode': barcode,
        'name': name,
        'brand': brand,
        'quantity': quantity ?? '',
        'cache_only': cacheOnly,
        'refresh': refresh,
      }).timeout(const Duration(seconds: 30));
      final d = res.data;
      if (d is! Map) return const StorePrices('failed');
      final status = (d['status'] ?? 'failed').toString();
      if (status != 'ok') return StorePrices(status);
      final list = (d['results'] as List?) ?? const [];
      return StorePrices(
        'ok',
        offers: sortByRelevance([
          for (final r in list)
            if (r is Map && r['price'] is num) StoreOffer.fromJson(r)
        ], name: name, brand: brand),
        fetchedAt: DateTime.tryParse((d['fetched_at'] ?? '').toString())?.toLocal(),
        query: (d['query'] ?? '').toString(),
        cached: d['cached'] == true,
      );
    } on FunctionException catch (e) {
      final d = e.details;
      if (d is Map && d['status'] != null) return StorePrices(d['status'].toString());
      return const StorePrices('failed');
    } catch (_) {
      return const StorePrices('failed');
    }
  }

  /// Prices from ShopSavvy, looked up by barcode, via the `shopsavvy-prices` Supabase
  /// function (which holds the API key). Same answer shape as [stores]: [cacheOnly] only
  /// returns saved results (free); otherwise it may spend one of the month's lookups.
  /// Offers are cheapest first (matched by barcode, so no relevance sorting needed).
  static Future<StorePrices> shopSavvy({
    required String barcode,
    bool cacheOnly = false,
    bool refresh = false,
  }) async {
    // Switched off (paid API): no call is made at all.
    if (!AppConfig.shopSavvyEnabled) return const StorePrices('disabled');
    if (!AppConfig.hasSupabase || AppConfig.demo || barcode.isEmpty) return const StorePrices('not_configured');
    try {
      final res = await Supabase.instance.client.functions.invoke('shopsavvy-prices', body: {
        'barcode': barcode,
        'cache_only': cacheOnly,
        'refresh': refresh,
      }).timeout(const Duration(seconds: 30));
      final d = res.data;
      if (d is! Map) return const StorePrices('failed');
      final status = (d['status'] ?? 'failed').toString();
      if (status != 'ok') return StorePrices(status);
      final list = (d['results'] as List?) ?? const [];
      return StorePrices(
        'ok',
        offers: [
          for (final r in list)
            if (r is Map && r['price'] is num)
              StoreOffer.fromJson({
                ...r,
                // Shown under the price: in stock / condition / shipping.
                'delivery': [r['availability'], r['condition'], r['delivery']]
                    .where((v) => v != null && v.toString().trim().isNotEmpty)
                    .join(' · '),
              })
        ]..sort((a, b) => a.price.compareTo(b.price)),
        fetchedAt: DateTime.tryParse((d['fetched_at'] ?? '').toString())?.toLocal(),
        cached: d['cached'] == true,
      );
    } on FunctionException catch (e) {
      final d = e.details;
      if (d is Map) debugPrint('shopsavvy-prices: ${d['detail']}');
      if (d is Map && d['status'] != null) return StorePrices(d['status'].toString());
      return const StorePrices('failed');
    } catch (_) {
      return const StorePrices('failed');
    }
  }

  /// Search links at big US shops, by product name and brand (barcode when no name).
  /// The first [mainStoreCount] (Google Shopping, Walmart, Amazon) are shown right on the
  /// Price card; the rest are under Compare Other Stores.
  static const mainStoreCount = 3;

  static List<PriceLink> links({required String name, required String brand, required String barcode}) {
    final q = [brand, name].where((s) => s.trim().isNotEmpty).join(' ').trim();
    final query = q.isEmpty ? barcode : q;
    return [
      PriceLink('Google Shopping', Uri.https('www.google.com', '/search', {'tbm': 'shop', 'q': query})),
      PriceLink('Walmart', Uri.https('www.walmart.com', '/search', {'q': query})),
      PriceLink('Amazon', Uri.https('www.amazon.com', '/s', {'k': query})),
      PriceLink('Kroger', Uri.https('www.kroger.com', '/search', {'query': query})),
      PriceLink('Instacart', Uri.https('www.instacart.com', '/store/s', {'k': query})),
      PriceLink('Target', Uri.https('www.target.com', '/s', {'searchTerm': query})),
    ];
  }
}
