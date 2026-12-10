import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import 'app_state.dart';
import 'ingredient_filters.dart';

/// Share an ingredient list with a short code (and a QR code holding it); whoever
/// imports the code gets their own copy. Codes live in the `shared_lists` table
/// (made by the `create_shared_list()` function, read with `import_shared_list()`).
class SharedLists {
  /// What the QR code holds, e.g. "FSLIST:K7P2QX".
  static const qrPrefix = 'FSLIST:';

  static String qrData(String code) => '$qrPrefix$code';

  /// The code inside a scanned QR or typed text, or null.
  static String? codeFrom(String raw) {
    var s = raw.trim().toUpperCase();
    if (s.startsWith(qrPrefix)) s = s.substring(qrPrefix.length);
    s = s.replaceAll(RegExp(r'[^A-Z0-9]'), '');
    return s.length == 6 ? s : null;
  }

  /// How the shared lists are named in messages: '"Dairy" ingredient list' for
  /// one, 'ingredient lists (Dairy, Egg, Nuts)' for several.
  static String label(List<IngredientFilter> lists) => lists.length == 1
      ? '"${lists.first.name}" ingredient list'
      : '${lists.length} ingredient lists (${lists.map((f) => f.name).join(', ')})';

  /// The message sent with shared lists: the code, how to import it, and for
  /// people who don't have the app yet, where to get it.
  static String shareText(List<IngredientFilter> lists, String code) =>
      'Here ${lists.length == 1 ? 'is my' : 'are my'} ${label(lists)} for ${AppConfig.appName}. '
      'In the app go to Manage Ingredient Rules > Import and enter code $code (or scan the QR code).\n\n'
      'Don\'t have ${AppConfig.appName} yet? It checks food labels against your own ingredient rules. '
      'Get it here: ${AppConfig.appDownloadUrl}';

  static void _check() {
    if (AppConfig.demo || !AppConfig.hasSupabase) {
      throw 'Sharing needs the online app (not available in this build).';
    }
  }

  /// Saves a copy of [f] online and returns its 6-character code.
  static Future<String> share(IngredientFilter f) async {
    _check();
    final code = await Supabase.instance.client.rpc('create_shared_list', params: {
      'p_name': f.name,
      'p_color': f.color,
      'p_terms': f.terms,
    });
    return code.toString();
  }

  /// Saves copies of [lists] online under one 6-character code (one list uses
  /// the single-list code, as before).
  static Future<String> shareMany(List<IngredientFilter> lists) async {
    if (lists.length == 1) return share(lists.first);
    _check();
    final code = await Supabase.instance.client.rpc('create_shared_lists', params: {
      'p_lists': [
        for (final f in lists) {'name': f.name, 'color': f.color, 'terms': f.terms},
      ],
    });
    return code.toString();
  }

  /// Every list shared under [code] (empty if there is none).
  static Future<List<IngredientFilter>> fetchAll(String code) async {
    _check();
    final rows = await Supabase.instance.client.rpc('import_shared_lists', params: {'p_code': code});
    if (rows is! List) return const [];
    return [
      for (final row in rows)
        () {
          final r = Map<String, dynamic>.from(row as Map);
          return IngredientFilter(
            id: 'shared',
            name: (r['name'] ?? 'Shared list').toString(),
            color: (r['color'] as num?)?.toInt() ?? 0xFF607D8B,
            terms: ((r['terms'] as List?) ?? const [])
                .map((e) => IngredientFilters.clean(e.toString()))
                .toList(),
          );
        }(),
    ];
  }

  /// Adds [list] to the user's lists as a new list (just above Unlisted), renaming it
  /// if they already have one with that name. Returns the new list.
  static Future<IngredientFilter> addToMine(IngredientFilter list) async {
    final mine = AppState.I.filters;
    final names = mine.map((f) => f.name.toLowerCase()).toSet();
    var name = list.name;
    for (var i = 2; names.contains(name.toLowerCase()); i++) {
      name = '${list.name} ($i)';
    }
    final f = IngredientFilters.newList(mine, name)
        .copyWith(color: list.color, terms: [...{...list.terms.where((t) => t.isNotEmpty)}]);
    await AppState.I.saveFilters(IngredientFilters.withList(mine, f));
    return f;
  }
}
