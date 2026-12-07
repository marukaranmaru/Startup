import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';

/// A short description of an ingredient, from Wikipedia (free, no key).
class IngredientInfo {
  final String title; // "Whey"
  final String? description; // "Liquid remaining after milk has been curdled and strained"
  final String extract; // first paragraph
  final String? url;
  const IngredientInfo(this.title, this.description, this.extract, this.url);
}

class IngredientInfoApi {
  static const _headers = {'Api-User-Agent': 'FoodScanner/0.1 (Flutter; github.com/marukaranmaru)'};
  static final _cache = <String, IngredientInfo?>{};

  /// Null when nothing is found or there is no connection.
  static Future<IngredientInfo?> fetch(String word) async {
    final w = word.trim().toLowerCase();
    if (w.isEmpty || AppConfig.demo) return null;
    if (_cache.containsKey(w)) return _cache[w];
    IngredientInfo? info;
    try {
      info = await _summary(w);
      if (info == null) {
        final title = await _search(w);
        if (title != null) info = await _summary(title);
      }
    } catch (_) {
      return null; // offline: don't cache, try again next time
    }
    _cache[w] = info;
    return info;
  }

  static Future<IngredientInfo?> _summary(String title) async {
    final t = title.isEmpty ? title : title[0].toUpperCase() + title.substring(1);
    final uri = Uri.parse(
        'https://en.wikipedia.org/api/rest_v1/page/summary/${Uri.encodeComponent(t.replaceAll(' ', '_'))}?redirect=true');
    final res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) return null;
    final j = jsonDecode(utf8.decode(res.bodyBytes)) as Map<String, dynamic>;
    if (j['type'] == 'disambiguation') return null;
    final extract = (j['extract'] ?? '').toString().trim();
    if (extract.isEmpty) return null;
    final urls = j['content_urls'];
    final page = urls is Map ? (urls['mobile'] ?? urls['desktop']) : null;
    final url = page is Map ? page['page']?.toString() : null;
    return IngredientInfo(
      (j['title'] ?? t).toString(),
      j['description']?.toString(),
      extract,
      url,
    );
  }

  /// The best Wikipedia page title for a food ingredient.
  static Future<String?> _search(String word) async {
    final uri = Uri.https('en.wikipedia.org', '/w/api.php', {
      'action': 'query',
      'list': 'search',
      'srsearch': '$word food ingredient',
      'srlimit': '1',
      'format': 'json',
      'origin': '*',
    });
    final res = await http.get(uri, headers: _headers).timeout(const Duration(seconds: 10));
    if (res.statusCode != 200) return null;
    final hits = (jsonDecode(res.body)['query']?['search'] as List?) ?? const [];
    return hits.isEmpty ? null : hits.first['title']?.toString();
  }
}
