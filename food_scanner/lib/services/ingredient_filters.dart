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

  const IngredientFilter({
    required this.id,
    required this.name,
    required this.color,
    required this.terms,
    this.catchAll = false,
  });

  bool get builtIn => IngredientFilters.defaultIds.contains(id);

  IngredientFilter copyWith({String? name, int? color, List<String>? terms}) => IngredientFilter(
        id: id,
        name: name ?? this.name,
        color: color ?? this.color,
        terms: terms ?? this.terms,
        catchAll: catchAll,
      );

  Map<String, dynamic> toJson() => {
        'id': id,
        'name': name,
        'color': color,
        'terms': terms,
        if (catchAll) 'catch_all': true,
      };

  factory IngredientFilter.fromJson(Map<String, dynamic> j) => IngredientFilter(
        id: j['id'].toString(),
        name: (j['name'] ?? '').toString(),
        color: (j['color'] as num?)?.toInt() ?? 0xFF607D8B,
        terms: ((j['terms'] as List?) ?? const []).map((e) => e.toString()).toList(),
        catchAll: j['catch_all'] == true,
      );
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

  static const colors = <int>[
    0xFFE0453A, 0xFFF29A2E, 0xFF3B82F6, 0xFF1E9E4A,
    0xFF8E44AD, 0xFF00897B, 0xFFB7791F, 0xFFD81B60, 0xFF546E7A,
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

  /// Puts the Vegan (catch-all) list last, adds it back if missing.
  static List<IngredientFilter> normalise(List<IngredientFilter> list) {
    final others = list.where((f) => !f.catchAll).toList();
    final veg = list.where((f) => f.catchAll).toList();
    return [...others, veg.isNotEmpty ? veg.first : defaults().last];
  }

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

  static RegExp _pattern(String term) =>
      RegExp('(?<![a-z])${RegExp.escape(term)}(s|es)?(?![a-z])');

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

  /// Ingredients grouped by list, in list order; empty lists are left out.
  static List<(IngredientFilter, List<IngredientMatch>)> group(
      List<String> ingredients, List<IngredientFilter> filters) {
    final byId = <String, List<IngredientMatch>>{};
    for (final i in ingredients) {
      final m = classify(i, filters);
      (byId[m.filter.id] ??= []).add(m);
    }
    return [
      for (final f in filters)
        if (byId[f.id] != null) (f, byId[f.id]!),
    ];
  }

  /// The word to move for an ingredient: the word that matched, or the
  /// ingredient's own name without the part in brackets.
  static String termFor(IngredientMatch m) =>
      m.term ?? clean(m.text.replaceAll(RegExp(r'\s*[(\[].*'), ''));

  /// Puts [term] in the list [toId] and takes it out of every other list,
  /// so each word is in one list only.
  static List<IngredientFilter> moveTerm(List<IngredientFilter> filters, String term, String toId) {
    final t = clean(term);
    if (t.isEmpty) return filters;
    return [
      for (final f in filters)
        f.id == toId
            ? f.copyWith(terms: f.terms.contains(t) ? f.terms : [...f.terms, t])
            : f.copyWith(terms: f.terms.where((x) => x != t).toList()),
    ];
  }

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
