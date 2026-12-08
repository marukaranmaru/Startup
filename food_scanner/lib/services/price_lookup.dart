import 'dart:convert';

import 'package:http/http.dart' as http;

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
