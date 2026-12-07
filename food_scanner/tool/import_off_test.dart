// One-time bulk import of popular foods from Open Food Facts into our Supabase
// `products` / `ingredients` tables, scored with the app's own scoring code.
//
// Runs as a test so it can reuse the app's Dart code; normally started from the
// "Food Scanner import" GitHub Actions workflow. Run it by hand with:
//   IMPORT_MAX=20000 flutter test tool/import_off_test.dart
//
// Settings (environment variables, all optional):
//   IMPORT_MAX         how many products to import (default 20000)
//   IMPORT_COUNTRY     Open Food Facts country tag (default en:united-states)
//   IMPORT_START_PAGE  page to start from, to resume a stopped run (default 1)
//   SUPABASE_URL / SUPABASE_ANON_KEY   default to the app's built-in project
//
// Open Food Facts allows about 10 search requests a minute, so the import waits
// between pages: 20,000 products (200 pages) take roughly 25-40 minutes.
// Products someone has already scanned are left as they are.

import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:food_scanner/config.dart';
import 'package:food_scanner/models/product.dart';
import 'package:food_scanner/services/off_api.dart';
import 'package:food_scanner/services/scoring.dart';
import 'package:http/http.dart' as http;

const _pageSize = 100;
const _headers = {'User-Agent': 'FoodScanner/0.1 (Flutter; github.com/marukaranmaru) bulk-import'};

void main() {
  test('import Open Food Facts products', () async {
    final env = Platform.environment;
    final max = int.tryParse(env['IMPORT_MAX'] ?? '') ?? 20000;
    final country = (env['IMPORT_COUNTRY'] ?? '').trim().isEmpty ? 'en:united-states' : env['IMPORT_COUNTRY']!.trim();
    var page = int.tryParse(env['IMPORT_START_PAGE'] ?? '') ?? 1;
    final url = (env['SUPABASE_URL'] ?? '').isNotEmpty ? env['SUPABASE_URL']! : AppConfig.supabaseUrl;
    final key = (env['SUPABASE_ANON_KEY'] ?? '').isNotEmpty ? env['SUPABASE_ANON_KEY']! : AppConfig.supabaseAnonKey;

    var imported = 0;
    var skipped = 0;
    final started = DateTime.now();
    stdout.writeln('Importing up to $max products ($country), starting at page $page');

    while (imported < max) {
      final products = await _searchPage(country, page);
      if (products == null) {
        stdout.writeln('Stopping: Open Food Facts kept failing on page $page. Resume with IMPORT_START_PAGE=$page');
        break;
      }
      if (products.isEmpty) {
        stdout.writeln('No more products after page ${page - 1}.');
        break;
      }

      final items = <Map<String, dynamic>>[];
      for (final raw in products) {
        final code = (raw['code'] ?? '').toString();
        final name = (raw['product_name_en'] ?? raw['product_name'] ?? '').toString().trim();
        if (!RegExp(r'^\d{6,14}$').hasMatch(code) || name.isEmpty) {
          skipped++;
          continue;
        }
        final p = Product.fromOff(raw);
        final s = scoreProduct(p);
        if (!s.hasNutritionData) {
          skipped++;
          continue;
        }
        items.add({'barcode': code, 'data': raw, 'score': s.score, 'ingredients': p.ingredientList});
      }

      // Send in batches of 50 to keep each request small.
      for (var i = 0; i < items.length; i += 50) {
        final batch = items.sublist(i, (i + 50).clamp(0, items.length));
        await _save(url, key, batch);
      }
      imported += items.length;
      final mins = DateTime.now().difference(started).inMinutes;
      stdout.writeln('Page $page: saved ${items.length} (total $imported, skipped $skipped, $mins min)');
      page++;

      if (products.length < _pageSize) break;
      // Stay under Open Food Facts' search rate limit (about 10 requests a minute).
      await Future<void>.delayed(const Duration(seconds: 7));
    }
    stdout.writeln('Done: $imported products imported, $skipped skipped. Next page would be $page.');
  }, timeout: Timeout.none);
}

/// One page of products sold in [country] that have nutrition facts, most popular first.
/// Uses Open Food Facts' classic search (cgi/search.pl), which filters reliably by
/// country and state; falls back to the v2 search API. Returns null if both keep failing.
Future<List<Map<String, dynamic>>?> _searchPage(String country, int page) async {
  final countryName = country.replaceFirst(RegExp(r'^[a-z]{2}:'), '');
  final classic = Uri.parse('https://world.openfoodfacts.org/cgi/search.pl').replace(queryParameters: {
    'action': 'process',
    'json': '1',
    'tagtype_0': 'countries',
    'tag_contains_0': 'contains',
    'tag_0': countryName,
    'tagtype_1': 'states',
    'tag_contains_1': 'contains',
    'tag_1': 'en:nutrition-facts-completed',
    'sort_by': 'unique_scans_n',
    'page_size': '$_pageSize',
    'page': '$page',
    'fields': OffApi.importFields,
  });
  final v2 = Uri.parse('https://world.openfoodfacts.org/api/v2/search').replace(queryParameters: {
    'countries_tags_en': countryName,
    'sort_by': 'unique_scans_n',
    'page_size': '$_pageSize',
    'page': '$page',
    'fields': OffApi.importFields,
  });
  for (final uri in [classic, v2]) {
    for (var attempt = 1; attempt <= 4; attempt++) {
      try {
        final res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 90));
        if (res.statusCode == 200) {
          final body = jsonDecode(res.body) as Map<String, dynamic>;
          final list = (body['products'] as List? ?? [])
              .map((e) => Map<String, dynamic>.from(e as Map))
              .toList();
          stdout.writeln('${uri.path}: page $page has ${list.length} products (total ${body['count']})');
          if (list.isNotEmpty || page > 1) return list;
          break; // empty first page: try the other search
        }
        stdout.writeln('Open Food Facts answered ${res.statusCode} on page $page (try $attempt)');
      } catch (e) {
        stdout.writeln('Open Food Facts request failed on page $page (try $attempt): $e');
      }
      await Future<void>.delayed(Duration(seconds: 20 * attempt));
    }
  }
  return page == 1 ? <Map<String, dynamic>>[] : null;
}

Future<void> _save(String url, String key, List<Map<String, dynamic>> batch) async {
  for (var attempt = 1; attempt <= 4; attempt++) {
    try {
      final res = await http
          .post(
            Uri.parse('$url/rest/v1/rpc/import_products'),
            headers: {
              'apikey': key,
              'Authorization': 'Bearer $key',
              'Content-Type': 'application/json',
            },
            body: jsonEncode({'p_items': batch}),
          )
          .timeout(const Duration(seconds: 60));
      if (res.statusCode >= 200 && res.statusCode < 300) return;
      stdout.writeln('Saving failed (${res.statusCode}): ${res.body}');
    } catch (e) {
      stdout.writeln('Saving failed: $e');
    }
    await Future<void>.delayed(Duration(seconds: 5 * attempt));
  }
  throw Exception('Could not save a batch to Supabase after 4 tries');
}
