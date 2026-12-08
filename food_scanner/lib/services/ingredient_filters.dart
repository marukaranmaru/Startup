import 'dart:convert';

/// One of the user's ingredient lists, e.g. "Non-veg" with beef, chicken, gelatin...
/// Each user has their own copy: moving "egg" from Egg to Vegetarian only changes theirs.
class IngredientFilter {
  final String id; // 'nonveg', 'egg', 'dairy', 'vegetarian', 'veg' (Vegan) for the built-in lists; 'c<time>' for the user's own
  final String name;
  final int color; // ARGB
  final List<String> terms; // lower case words or phrases
  /// The Vegan list: catches every ingredient that no other list names.
  final bool catchAll;
  /// What a scan does when a product has an ingredient from this list:
  /// [AlertLevel.alert] (banner at the top, vibration, highlighted ingredients),
  /// [AlertLevel.highlight] (ingredients coloured in the list) or
  /// [AlertLevel.silent] (nothing shown; the list is just for reference).
  /// Built-in lists start as highlight, the user's own lists as alert.
  /// Vegan (the catch-all) is always highlight.
  final String alertLevel;

  const IngredientFilter({
    required this.id,
    required this.name,
    required this.color,
    required this.terms,
    this.catchAll = false,
    this.alertLevel = AlertLevel.highlight,
  });

  bool get alerts => alertLevel == AlertLevel.alert && !catchAll;
  bool get silent => alertLevel == AlertLevel.silent && !catchAll;

  bool get builtIn => IngredientFilters.defaultIds.contains(id);

  IngredientFilter copyWith({String? name, int? color, List<String>? terms, String? alertLevel}) =>
      IngredientFilter(
        id: id,
        name: name ?? this.name,
        color: color ?? this.color,
        terms: terms ?? this.terms,
        catchAll: catchAll,
        alertLevel: alertLevel ?? this.alertLevel,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'color': color,
        'terms': terms,
        if (catchAll) 'catch_all': true,
        'alert': alertLevel,
      };

  factory IngredientFilter.fromJson(Map<String, dynamic> j) {
    final id = j['id'].toString();
    final level = j['alert']?.toString();
    return IngredientFilter(
      id: id,
      name: (j['name'] ?? '').toString(),
      color: (j['color'] as num?)?.toInt() ?? 0xFF607D8B,
      terms: ((j['terms'] as List?) ?? const []).map((e) => e.toString()).toList(),
      catchAll: j['catch_all'] == true,
      alertLevel: AlertLevel.all.contains(level)
          ? level!
          : (IngredientFilters.defaultIds.contains(id) ? AlertLevel.highlight : AlertLevel.alert),
    );
  }
}

/// Alert levels a list can have (see [IngredientFilter.alertLevel]).
class AlertLevel {
  static const alert = 'alert';
  static const highlight = 'highlight';
  static const silent = 'silent';
  static const all = [alert, highlight, silent];

  static String label(String level) => switch (level) {
        alert => 'Alert',
        silent => 'Silent',
        _ => 'Highlight',
      };

  static String describe(String level) => switch (level) {
        alert => 'A banner at the top of the result and a vibration, plus the ingredients highlighted. '
            'For allergies and things you never want to buy.',
        silent => 'Nothing shows when you scan. Keep the list for reference only.',
        _ => 'The ingredients are coloured in this list on the result. No banner or vibration.',
      };
}

/// An ingredient from a product, and which of the user's lists it falls in.
class IngredientMatch {
  final String text; // as on the package, e.g. "Whole eggs"
  final IngredientFilter filter;
  /// The word in [filter] that matched, e.g. "egg". Null for Vegan by default
  /// (no list named it).
  final String? term;
  const IngredientMatch(this.text, this.filter, this.term);
}

class IngredientFilters {
  static const defaultIds = {'nonveg', 'egg', 'dairy', 'vegetarian', 'veg'};

  /// Colours a list can have.
  static const colors = <int>[
    0xFFE0453A, 0xFFF29A2E, 0xFFF2C12E, 0xFF7CC242, 0xFF1E9E4A, 0xFF00897B,
    0xFF3B82F6, 0xFF3949AB, 0xFF8E44AD, 0xFFD81B60, 0xFFB7791F, 0xFF546E7A,
  ];

  static List<IngredientFilter> defaults() => const [
        IngredientFilter(id: 'nonveg', name: 'Non-veg', color: 0xFFE0453A, terms: [
          'meat', 'beef', 'pork', 'chicken', 'turkey', 'duck', 'lamb', 'mutton', 'goat', 'veal',
          'venison', 'bacon', 'ham', 'sausage', 'pepperoni', 'salami', 'prosciutto', 'chorizo',
          'jerky', 'fish', 'tuna', 'salmon', 'cod', 'anchovy', 'anchovies', 'sardine', 'mackerel',
          'tilapia', 'shrimp', 'prawn', 'crab', 'lobster', 'shellfish', 'oyster', 'clam', 'mussel',
          'scallop', 'squid', 'calamari', 'octopus', 'gelatin', 'gelatine', 'lard', 'tallow', 'suet',
          'collagen', 'bone broth', 'fish sauce', 'oyster sauce', 'carmine', 'cochineal', 'rennet',
          'animal fat', 'isinglass',
        ]),
        IngredientFilter(id: 'egg', name: 'Egg', color: 0xFFF29A2E, terms: [
          'egg', 'egg white', 'egg yolk', 'whole egg', 'dried egg', 'albumen', 'albumin',
          'mayonnaise', 'meringue',
        ]),
        IngredientFilter(id: 'dairy', name: 'Dairy', color: 0xFF3B82F6, terms: [
          'milk', 'skim milk', 'nonfat milk', 'milkfat', 'milk fat', 'milk powder', 'milk solids',
          'butter', 'buttermilk', 'cream', 'sour cream', 'cheese', 'whey', 'casein', 'caseinate',
          'lactose', 'yogurt', 'yoghurt', 'ghee', 'curd', 'paneer', 'kefir', 'condensed milk',
        ]),
        // Vegetarian: from animals but not meat, egg or dairy (e.g. honey).
        IngredientFilter(id: 'vegetarian', name: 'Vegetarian', color: 0xFF7CC242, terms: [
          'honey', 'beeswax', 'shellac', 'lanolin', 'royal jelly', 'propolis', 'bee pollen',
          'vitamin d3',
        ]),
        // Vegan: everything no other list names (plant foods). Its own words are plant
        // foods that contain a dairy word, so "peanut butter" is not counted as butter.
        IngredientFilter(id: 'veg', name: 'Vegan', color: 0xFF1E9E4A, catchAll: true, terms: [
          'peanut butter', 'almond butter', 'cashew butter', 'nut butter', 'sunflower butter',
          'seed butter', 'cocoa butter', 'shea butter', 'apple butter', 'coconut milk',
          'coconut cream', 'cream of coconut', 'almond milk', 'oat milk', 'soy milk', 'rice milk',
          'cashew milk', 'cream of tartar',
        ]),
      ];

  /// Keeps the user's order and adds the Vegan (catch-all) list back if missing.
  static List<IngredientFilter> normalise(List<IngredientFilter> list) =>
      list.any((f) => f.catchAll) ? list : [...list, defaults().last];

  static String encode(List<IngredientFilter> list) =>
      jsonEncode([for (final f in list) f.toJson()]);

  static List<IngredientFilter>? decode(dynamic raw) {
    try {
      final data = raw is String ? jsonDecode(raw) : raw;
      if (data is! List || data.isEmpty) return null;
      return normalise([for (final e in data) IngredientFilter.fromJson(Map<String, dynamic>.from(e as Map))]);
    } catch (_) {
      return null;
    }
  }

  static String clean(String term) =>
      term.toLowerCase().replaceAll(RegExp(r'\s+'), ' ').trim();

  /// Plural words that stay as they are (they are not plurals of a food word,
  /// or the singular reads wrong). Same list as `ingredient_match_key` in
  /// supabase/schema.sql.
  static const _keepPlural = {
    'molasses', 'oats', 'greens', 'grits', 'brussels', 'swiss', 'citrus', 'hummus',
    'couscous', 'asparagus', 'octopus', 'propolis', 'isinglass', 'series', 'species',
  };

  /// "-ie" words whose plural ends in "ies" but whose singular is not "-y".
  static const _ieWords = {
    'cookies', 'brownies', 'pies', 'smoothies', 'veggies', 'calories', 'ties', 'goodies', 'sweeties',
  };

  /// The singular of one word: "eggs" -> "egg", "tomatoes" -> "tomato",
  /// "berries" -> "berry", "peaches" -> "peach". Short words, words ending in
  /// ss/us/is and the [_keepPlural] words are left alone.
  static String singularWord(String w) {
    if (w.length <= 3 || _keepPlural.contains(w) || !RegExp(r'^[a-z]+$').hasMatch(w)) return w;
    if (w.endsWith('ss') || w.endsWith('us') || w.endsWith('is')) return w;
    if (_ieWords.contains(w)) return w.substring(0, w.length - 1);
    if (w.endsWith('ies') && w.length > 4) return '${w.substring(0, w.length - 3)}y';
    if (w.endsWith('oes') ||
        w.endsWith('ches') ||
        w.endsWith('shes') ||
        w.endsWith('sses') ||
        w.endsWith('xes') ||
        w.endsWith('zes')) {
      return w.substring(0, w.length - 2);
    }
    if (w.endsWith('s')) return w.substring(0, w.length - 1);
    return w;
  }

  /// How a word is saved in a list: lower case, single spaces, last word made
  /// singular ("Egg Whites " -> "egg white"). Every list word with the same
  /// form is the same ingredient, and links to one row in the `ingredients`
  /// table (its `match_key`).
  static String canonical(String term) {
    final t = clean(term);
    if (t.isEmpty) return t;
    final i = t.lastIndexOf(' ');
    return i < 0 ? singularWord(t) : '${t.substring(0, i + 1)}${singularWord(t.substring(i + 1))}';
  }

  /// True when [a] and [b] are the same word, allowing a plural ending
  /// ("egg" / "eggs", "tomato" / "tomatoes", "berry" / "berries").
  static bool sameWord(String a, String b) {
    a = clean(a);
    b = clean(b);
    if (a == b || canonical(a) == canonical(b)) return true;
    final s = a.length < b.length ? a : b, l = a.length < b.length ? b : a;
    return l == '${s}s' || l == '${s}es';
  }

  /// The word already in [terms] that is the same as [term], if any.
  static String? existing(List<String> terms, String term) {
    for (final x in terms) {
      if (sameWord(x, term)) return x;
    }
    return null;
  }

  static RegExp _pattern(String term) {
    // "berry" also matches "berries"; every word matches its s/es plural.
    final y = RegExp(r'[^aeiou]y$').hasMatch(term);
    final body = y
        ? '${RegExp.escape(term.substring(0, term.length - 1))}(?:y|ies)'
        : '${RegExp.escape(term)}(?:s|es)?';
    return RegExp('(?<![a-z])$body(?![a-z])');
  }

  /// Which list an ingredient falls in. The first list (in the user's order)
  /// that names it wins; a word inside a longer phrase from any list does not
  /// count ("butter" in "peanut butter"); anything not named goes to Vegan.
  static IngredientMatch classify(String ingredient, List<IngredientFilter> filters) {
    final text = ingredient.toLowerCase();
    final hits = <_Hit>[];
    for (var i = 0; i < filters.length; i++) {
      for (final term in filters[i].terms) {
        if (term.isEmpty) continue;
        for (final m in _pattern(term).allMatches(text)) {
          hits.add(_Hit(m.start, m.end, i, filters[i], term));
        }
      }
    }
    final kept = <_Hit>[];
    for (var a = 0; a < hits.length; a++) {
      final h = hits[a];
      var covered = false;
      for (var b = 0; b < hits.length && !covered; b++) {
        if (a == b) continue;
        final o = hits[b];
        covered = o.start <= h.start &&
            o.end >= h.end &&
            ((o.end - o.start) > (h.end - h.start) || o.order < h.order);
      }
      if (!covered) kept.add(h);
    }
    kept.sort((a, b) => a.order != b.order ? a.order.compareTo(b.order) : a.start.compareTo(b.start));
    final veg = filters.firstWhere((f) => f.catchAll, orElse: () => filters.last);
    if (kept.isEmpty) return IngredientMatch(ingredient, veg, null);
    final best = kept.first;
    return IngredientMatch(ingredient, best.f, best.term);
  }

  /// Every list an ingredient is in. One ingredient can be in several lists
  /// (when the user copied its word). The first match is the same list
  /// [classify] picks. A word inside a longer phrase from any list still does
  /// not count, and Vegan (the catch-all) only shows up when no other list
  /// names the ingredient, or when Vegan names the very same word too.
  static List<IngredientMatch> classifyAll(String ingredient, List<IngredientFilter> filters) {
    final text = ingredient.toLowerCase();
    final hits = <_Hit>[];
    for (var i = 0; i < filters.length; i++) {
      for (final term in filters[i].terms) {
        if (term.isEmpty) continue;
        for (final m in _pattern(term).allMatches(text)) {
          hits.add(_Hit(m.start, m.end, i, filters[i], term));
        }
      }
    }
    final kept = <_Hit>[];
    for (var a = 0; a < hits.length; a++) {
      final h = hits[a];
      var covered = false;
      for (var b = 0; b < hits.length && !covered; b++) {
        if (a == b) continue;
        final o = hits[b];
        covered = o.start <= h.start && o.end >= h.end && (o.end - o.start) > (h.end - h.start);
      }
      if (!covered) kept.add(h);
    }
    final named = kept.where((h) => !h.f.catchAll).toList();
    if (named.isEmpty) return [classify(ingredient, filters)];
    final shown = <_Hit>[
      ...named,
      ...kept.where((h) => h.f.catchAll && named.any((n) => n.start == h.start && n.end == h.end)),
    ]..sort((a, b) => a.order != b.order ? a.order.compareTo(b.order) : a.start.compareTo(b.start));
    final out = <IngredientMatch>[];
    final seen = <String>{};
    for (final h in shown) {
      if (seen.add(h.f.id)) out.add(IngredientMatch(ingredient, h.f, h.term));
    }
    return out;
  }

  /// The lists a scan uses: every list except Silent ones.
  static List<IngredientFilter> active(List<IngredientFilter> filters) =>
      filters.where((f) => !f.silent).toList();

  /// The product's ingredients that are in Alert lists, grouped by list.
  static List<(IngredientFilter, List<IngredientMatch>)> alertsFor(
          List<String> ingredients, List<IngredientFilter> filters) =>
      group(ingredients, active(filters)).where((g) => g.$1.alerts).toList();

  /// Ingredients grouped by list, in list order; empty lists are left out.
  /// An ingredient in several lists shows up in each of them.
  static List<(IngredientFilter, List<IngredientMatch>)> group(
      List<String> ingredients, List<IngredientFilter> filters) {
    final byId = <String, List<IngredientMatch>>{};
    for (final i in ingredients) {
      for (final m in classifyAll(i, filters)) {
        (byId[m.filter.id] ??= []).add(m);
      }
    }
    return [
      for (final f in filters)
        if (byId[f.id] != null) (f, byId[f.id]!),
    ];
  }

  /// The lists whose words include [term], in the user's order.
  static List<IngredientFilter> listsWith(List<IngredientFilter> filters, String term) {
    final t = clean(term);
    return [for (final f in filters) if (existing(f.terms, t) != null) f];
  }

  /// Search the words of every list. Returns each list that has a matching
  /// word, with the matching words (exact match first).
  static List<(IngredientFilter, List<String>)> search(List<IngredientFilter> filters, String query) {
    final q = clean(query);
    if (q.isEmpty) return const [];
    return [
      for (final f in filters)
        if (f.terms.any((t) => t.contains(q)))
          (
            f,
            f.terms.where((t) => t.contains(q)).toList()
              ..sort((a, b) {
                if (a == q) return -1;
                if (b == q) return 1;
                final s = a.startsWith(q) ? 0 : 1, s2 = b.startsWith(q) ? 0 : 1;
                return s != s2 ? s.compareTo(s2) : a.compareTo(b);
              }),
          ),
    ];
  }

  /// The word to move for an ingredient: the word that matched, or the
  /// ingredient's own name without the part in brackets.
  static String termFor(IngredientMatch m) =>
      m.term ?? clean(m.text.replaceAll(RegExp(r'\s*[(\[].*'), ''));

  /// Puts [term] in the list [toId]. With [fromId] it is taken out of that
  /// list only (a move from one list to another; other lists keep it).
  /// Without [fromId] it is taken out of every other list.
  static List<IngredientFilter> moveTerm(List<IngredientFilter> filters, String term, String toId,
      {String? fromId}) {
    final t = canonical(term);
    if (t.isEmpty) return filters;
    return [
      for (final f in filters)
        if (f.id == toId)
          f.copyWith(terms: existing(f.terms, t) != null ? f.terms : [...f.terms, t])
        else if (fromId == null || f.id == fromId)
          f.copyWith(terms: f.terms.where((x) => !sameWord(x, t)).toList())
        else
          f,
    ];
  }

  /// Adds [term] to the list [toId] and leaves it in every list it is already in.
  static List<IngredientFilter> copyTerm(List<IngredientFilter> filters, String term, String toId) {
    final t = canonical(term);
    if (t.isEmpty) return filters;
    return [
      for (final f in filters)
        f.id == toId && existing(f.terms, t) == null ? f.copyWith(terms: [...f.terms, t]) : f,
    ];
  }

  /// A new, empty list called [name], with a colour not used yet.
  static IngredientFilter newList(List<IngredientFilter> filters, String name) {
    final used = filters.map((f) => f.color).toSet();
    final color = colors.firstWhere((c) => !used.contains(c), orElse: () => colors[filters.length % colors.length]);
    return IngredientFilter(
      id: 'c${DateTime.now().millisecondsSinceEpoch}',
      name: name.trim(),
      color: color,
      terms: const [],
      alertLevel: AlertLevel.alert,
    );
  }

  /// [filters] with [f] added just above Vegan.
  static List<IngredientFilter> withList(List<IngredientFilter> filters, IngredientFilter f) =>
      [...filters.where((x) => !x.catchAll), f, ...filters.where((x) => x.catchAll)];

  /// Puts a built-in list back to its default words.
  static List<IngredientFilter> resetList(List<IngredientFilter> filters, String id) {
    final def = defaults().firstWhere((f) => f.id == id);
    var out = filters;
    for (final t in def.terms) {
      out = moveTerm(out, t, id);
    }
    return [
      for (final f in out) f.id == id ? f.copyWith(name: def.name) : f,
    ];
  }
}

class _Hit {
  final int start, end, order;
  final IngredientFilter f;
  final String term;
  const _Hit(this.start, this.end, this.order, this.f, this.term);
}
