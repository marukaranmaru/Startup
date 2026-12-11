import 'dart:convert';

import 'list_templates.dart';

/// One of the user's ingredient lists, e.g. "Non-veg" with beef, chicken, gelatin...
/// Each user has their own copy: moving "egg" from Egg to Vegetarian only changes theirs.
class IngredientFilter {
  final String id; // 'nonveg', 'egg', 'dairy', 'vegetarian', 'veg' (Vegan), 'unlisted' for the built-in lists; 'c<time>' for the user's own
  final String name;
  final int color; // ARGB
  final List<String> terms; // lower case words or phrases
  /// The Unlisted list: catches every ingredient that no other list names.
  /// (Vegan used to do this; it is now a normal list of known vegan ingredients.)
  final bool catchAll;
  /// What a scan does when a product has an ingredient from this list:
  /// [AlertLevel.alert] (banner at the top, vibration, highlighted ingredients),
  /// [AlertLevel.highlight] (ingredients coloured in the list) or
  /// [AlertLevel.silent] (nothing shown; the list is just for reference).
  /// Built-in lists start as highlight, the user's own lists as alert.
  /// Unlisted (the catch-all) starts as silent.
  final String alertLevel;

  const IngredientFilter({
    required this.id,
    required this.name,
    required this.color,
    required this.terms,
    this.catchAll = false,
    this.alertLevel = AlertLevel.highlight,
  });

  bool get alerts => alertLevel == AlertLevel.alert;
  bool get silent => alertLevel == AlertLevel.silent;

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
          : id == IngredientFilters.unlistedId
              ? AlertLevel.silent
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
        _ => 'The ingredients are shown in bold, in this list\'s colour, on the result. No banner or vibration.',
      };
}

/// An ingredient from a product, and which of the user's lists it falls in.
class IngredientMatch {
  final String text; // as on the package, e.g. "Whole eggs"
  final IngredientFilter filter;
  /// The word in [filter] that matched, e.g. "egg". Null for Unlisted
  /// (no list named it).
  final String? term;
  /// Every word in [filter] that matched, [term] first, e.g. ["eggs", "egg"] when
  /// the list has both. Empty for Unlisted.
  final List<String> terms;
  const IngredientMatch(this.text, this.filter, this.term, [this.terms = const []]);
}

class IngredientFilters {
  static const defaultIds = {'nonveg', 'egg', 'dairy', 'vegetarian', 'veg', unlistedId};
  static const unlistedId = 'unlisted';
  /// The catch-all system list (Dec 2026: was "Unlisted"). Its name is fixed.
  static const unlistedName = 'New/Unlisted';

  /// Lists of animal ingredients. An ingredient one of these names is never also
  /// shown as Vegan ("chicken broth (water, salt)" is Non-veg, not Vegan).
  static const animalIds = {'nonveg', 'egg', 'dairy', 'vegetarian'};

  /// Colours a list can have.
  static const colors = <int>[
    0xFFE0453A, 0xFFF29A2E, 0xFFF2C12E, 0xFF7CC242, 0xFF1E9E4A, 0xFF00897B,
    0xFF3B82F6, 0xFF3949AB, 0xFF8E44AD, 0xFFD81B60, 0xFFB7791F, 0xFF546E7A,
  ];

  static List<IngredientFilter> defaults() => const [
        IngredientFilter(id: 'nonveg', name: 'Non-Veg', color: 0xFFE0453A, terms: [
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
        // Vegan: known plant ingredients. A normal list: only what it names is Vegan.
        // Phrases like "peanut butter" also stop plant foods matching Dairy "butter".
        IngredientFilter(id: 'veg', name: 'Vegan', color: 0xFF1E9E4A, terms: veganTerms),
        // Unlisted: every ingredient that no list names, so nothing is called vegan
        // (or anything else) without a list saying so.
        IngredientFilter(
            id: unlistedId, name: unlistedName, color: 0xFF78909C, catchAll: true, terms: [],
            alertLevel: AlertLevel.silent),
      ];

  static const veganTerms = [
    'peanut butter', 'almond butter', 'cashew butter', 'nut butter', 'sunflower butter',
    'seed butter', 'cocoa butter', 'shea butter', 'apple butter', 'coconut milk',
    'coconut cream', 'cream of coconut', 'almond milk', 'oat milk', 'soy milk', 'rice milk',
    'cashew milk', 'cream of tartar',
    'water', 'salt', 'sea salt', 'sugar', 'cane sugar', 'brown sugar', 'corn syrup', 'glucose syrup',
    'maple syrup', 'agave', 'molasses', 'dextrose', 'maltodextrin', 'flour', 'wheat flour',
    'whole wheat flour', 'rice flour', 'corn flour', 'cornmeal', 'wheat', 'rice', 'brown rice', 'oats',
    'barley', 'rye', 'quinoa', 'corn', 'corn starch', 'cornstarch', 'starch', 'potato starch', 'tapioca',
    'potato', 'tomato', 'tomato paste', 'onion', 'garlic', 'carrot', 'celery', 'spinach', 'black pepper',
    'paprika', 'turmeric', 'cumin', 'cinnamon', 'ginger', 'spice', 'basil', 'oregano', 'parsley',
    'vinegar', 'lemon juice', 'lime juice', 'yeast', 'baking soda', 'baking powder',
    'sodium bicarbonate', 'citric acid', 'ascorbic acid', 'pectin', 'agar', 'guar gum', 'xanthan gum',
    'locust bean gum', 'gum arabic', 'carrageenan', 'soy lecithin', 'sunflower lecithin', 'soybean',
    'soy', 'tofu', 'soy sauce', 'pea protein', 'lentil', 'chickpea', 'bean', 'peanut', 'almond',
    'cashew', 'walnut', 'hazelnut', 'pecan', 'pistachio', 'sesame', 'sunflower seed', 'chia seed',
    'flaxseed', 'pumpkin seed', 'coconut', 'coconut oil', 'olive oil', 'sunflower oil', 'canola oil',
    'rapeseed oil', 'vegetable oil', 'palm oil', 'palm kernel oil', 'soybean oil', 'corn oil', 'cocoa',
    'cocoa powder', 'cocoa mass', 'coffee', 'tea', 'apple', 'banana', 'lemon', 'strawberry',
    'blueberry', 'raspberry', 'grape', 'raisin', 'mango', 'pineapple', 'vanilla extract',
    'eggplant', 'broccoli', 'cabbage', 'cucumber', 'bell pepper', 'zucchini', 'pea', 'mushroom',
    'lettuce', 'kale', 'peanut oil', 'sesame oil', 'oat flour',
  ];

  /// Keeps the user's order. Lists saved before Unlisted existed had Vegan as the
  /// catch-all: it becomes a normal list (their words plus the known vegan
  /// ingredients), and Unlisted is added at the end if missing.
  /// Title Case names for app and template lists saved before the rename
  /// (e.g. "Non-veg" -> "Non-Veg", "Tree nuts" -> "Tree Nuts"). Only an exact
  /// match ignoring case is changed, so the user's own names stay as typed.
  static IngredientFilter _canonicalName(IngredientFilter f) {
    final key = f.name.trim().toLowerCase();
    // The catch-all system list always has its fixed name (saved "Unlisted" included).
    String? name = f.id == unlistedId ? unlistedName : null;
    for (final d in defaults()) {
      if (f.id != unlistedId && d.id == f.id && d.name.toLowerCase() == key) name = d.name;
    }
    if (name == null && !f.builtIn) {
      for (final t in ListTemplates.all) {
        if (t.name.toLowerCase() == key) name = t.name;
      }
    }
    if (name == null || name == f.name) return f;
    return IngredientFilter(
        id: f.id, name: name, color: f.color, terms: f.terms, catchAll: f.catchAll, alertLevel: f.alertLevel);
  }

  static List<IngredientFilter> normalise(List<IngredientFilter> input) {
    final list = [for (final f in input) _canonicalName(f)];
    final out = [
      for (final f in list)
        if (f.catchAll && f.id != unlistedId)
          IngredientFilter(
            id: f.id,
            name: f.name,
            color: f.color,
            terms: {...f.terms, if (f.id == 'veg') ...veganTerms}.toList(),
            alertLevel: f.alertLevel,
          )
        else
          f,
    ];
    return _tidyUnlisted(out.any((f) => f.catchAll) ? out : [...out, defaults().last]);
  }

  /// Unlisted keeps the words that were removed from their last list, so every
  /// word stays in at least one list. A word another list names again (added,
  /// copied, moved, reset, imported) leaves Unlisted.
  static List<IngredientFilter> _tidyUnlisted(List<IngredientFilter> list) {
    final named = [for (final f in list) if (!f.catchAll) ...f.terms];
    return [
      for (final f in list)
        if (f.catchAll && f.terms.isNotEmpty)
          f.copyWith(terms: [
            for (final t in f.terms)
              if (existing(named, t) == null) t,
          ])
        else
          f,
    ];
  }

  /// Takes [term] out of the list [listId]. If no other list has it, it goes to
  /// Unlisted, so an ingredient is never left in no list at all. Words can't be
  /// removed from Unlisted itself (move them to another list instead).
  /// With [toUnlisted] false (a word the user added, not a primary ingredient)
  /// it is dropped completely instead.
  static List<IngredientFilter> removeTerm(List<IngredientFilter> filters, String listId, String term,
      {bool toUnlisted = true}) {
    final from = filters.where((f) => f.id == listId).firstOrNull;
    if (from == null || from.catchAll) return filters;
    final elsewhere = !toUnlisted ||
        filters.any((f) => f.id != listId && !f.catchAll && existing(f.terms, term) != null);
    final t = canonical(term);
    return [
      for (final f in filters)
        if (f.id == listId)
          f.copyWith(terms: f.terms.where((x) => x != term).toList())
        else if (f.catchAll && !elsewhere && t.isNotEmpty && existing(f.terms, t) == null)
          f.copyWith(terms: [...f.terms, t])
        else
          f,
    ];
  }

  /// Deletes the list [listId]. Its words that no other list has go to Unlisted.
  /// [primary]: the words that are primary ingredients; others (user-added) are
  /// dropped instead of going to Unlisted. Null treats every word as primary.
  static List<IngredientFilter> deleteList(List<IngredientFilter> filters, String listId,
      {Set<String>? primary}) {
    final gone = filters.where((f) => f.id == listId).firstOrNull;
    if (gone == null || gone.catchAll) return filters;
    var out = filters;
    for (final t in gone.terms) {
      out = removeTerm(out, listId, t, toUnlisted: primary == null || primary.contains(t.toLowerCase()));
    }
    return out.where((f) => f.id != listId).toList();
  }

  /// Drops Vegan hits on an ingredient that an animal list also names. Runs after
  /// longer phrases have covered shorter ones, so "peanut butter" (Vegan) still
  /// wins over Dairy "butter".
  static List<_Hit> _veganCheck(List<_Hit> hits) =>
      hits.any((h) => animalIds.contains(h.f.id)) ? hits.where((h) => h.f.id != 'veg').toList() : hits;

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
  /// count ("butter" in "peanut butter"); anything not named goes to Unlisted.
  static IngredientMatch classify(String ingredient, List<IngredientFilter> filters) {
    final text = ingredient.toLowerCase();
    var hits = <_Hit>[];
    for (var i = 0; i < filters.length; i++) {
      for (final term in filters[i].terms) {
        if (term.isEmpty) continue;
        for (final m in _pattern(term).allMatches(text)) {
          hits.add(_Hit(m.start, m.end, i, filters[i], term));
        }
      }
    }
    var kept = <_Hit>[];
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
    kept = _veganCheck(kept);
    kept.sort((a, b) => a.order != b.order ? a.order.compareTo(b.order) : a.start.compareTo(b.start));
    final unlisted = filters.firstWhere((f) => f.catchAll, orElse: () => filters.last);
    if (kept.isEmpty) return IngredientMatch(ingredient, unlisted, null);
    final best = kept.first;
    return IngredientMatch(ingredient, best.f, best.term);
  }

  /// Every list an ingredient is in. One ingredient can be in several lists
  /// (when the user copied its word). The first match is the same list
  /// [classify] picks. A word inside a longer phrase from any list still does
  /// not count, and Unlisted (the catch-all) only shows up when no other list
  /// names the ingredient. Vegan is left out when an animal list names it too.
  static List<IngredientMatch> classifyAll(String ingredient, List<IngredientFilter> filters) {
    final text = ingredient.toLowerCase();
    var hits = <_Hit>[];
    for (var i = 0; i < filters.length; i++) {
      for (final term in filters[i].terms) {
        if (term.isEmpty) continue;
        for (final m in _pattern(term).allMatches(text)) {
          hits.add(_Hit(m.start, m.end, i, filters[i], term));
        }
      }
    }
    var kept = <_Hit>[];
    for (var a = 0; a < hits.length; a++) {
      final h = hits[a];
      var covered = false;
      for (var b = 0; b < hits.length && !covered; b++) {
        if (a == b) continue;
        final o = hits[b];
        // A word of the user's own list (not an app list, not Unlisted) is never hidden by a
        // longer phrase from another list: "sugar" in their list still shows for "Cane sugar"
        // when Vegan has "cane sugar" (Dec 2026). App lists keep the rule ("butter" in Dairy
        // doesn't match "peanut butter").
        final own = !h.f.builtIn && !h.f.catchAll && o.f.id != h.f.id;
        covered = !own && o.start <= h.start && o.end >= h.end && (o.end - o.start) > (h.end - h.start);
      }
      if (!covered) kept.add(h);
    }
    kept = _veganCheck(kept);
    final named = kept.where((h) => !h.f.catchAll).toList();
    if (named.isEmpty) return [classify(ingredient, filters)];
    final shown = <_Hit>[
      ...named,
      ...kept.where((h) => h.f.catchAll && named.any((n) => n.start == h.start && n.end == h.end)),
    ]..sort((a, b) => a.order != b.order ? a.order.compareTo(b.order) : a.start.compareTo(b.start));
    // One match per list, carrying every word of that list that matched (a list
    // with both "egg" and "eggs" shows both for "Eggs" on the label).
    final out = <IngredientMatch>[];
    final seen = <String>{};
    for (final h in shown) {
      if (!seen.add(h.f.id)) continue;
      final words = <String>[];
      for (final o in shown) {
        if (o.f.id == h.f.id && !o.f.catchAll && !words.contains(o.term)) words.add(o.term);
      }
      out.add(IngredientMatch(ingredient, h.f, h.term, words));
    }
    return out;
  }

  /// The lists a scan uses: every list except Silent ones.
  static List<IngredientFilter> active(List<IngredientFilter> filters) =>
      // Unlisted stays in even when Silent, so unnamed ingredients still fall
      // into it (and are then hidden by [group]) instead of into another list.
      filters.where((f) => !f.silent || f.catchAll).toList();

  /// The product's ingredients that are in Alert lists, grouped by list.
  static List<(IngredientFilter, List<IngredientMatch>)> alertsFor(
          List<String> ingredients, List<IngredientFilter> filters) =>
      group(ingredients, active(filters)).where((g) => g.$1.alerts).toList();

  /// Ingredients grouped by list, in list order; empty lists are left out.
  /// An ingredient in several lists shows up in each of them.
  /// [showUnlisted]: keep Unlisted even when it is Silent (the product page shows
  /// every ingredient; Silent only means no highlight or alert there).
  static List<(IngredientFilter, List<IngredientMatch>)> group(
      List<String> ingredients, List<IngredientFilter> filters, {bool showUnlisted = false}) {
    final byId = <String, List<IngredientMatch>>{};
    for (final i in ingredients) {
      for (final m in classifyAll(i, filters)) {
        (byId[m.filter.id] ??= []).add(m);
      }
    }
    return [
      for (final f in filters)
        // A Silent Unlisted is left out: its ingredients are not shown.
        if (byId[f.id] != null && (showUnlisted || !(f.catchAll && f.silent))) (f, byId[f.id]!),
    ];
  }

  /// Scan Ingredients page: the product's ingredients that are on the user's
  /// own lists, grouped by list in the user's order. Silent lists and
  /// Unlisted (the catch-all) are left out.
  static List<(IngredientFilter, List<IngredientMatch>)> onLists(
          List<String> ingredients, List<IngredientFilter> filters) =>
      group(ingredients, active(filters)).where((g) => !g.$1.catchAll).toList();

  /// The ingredients that no list (other than Silent ones) names.
  static List<String> notOnLists(List<String> ingredients, List<IngredientFilter> filters) {
    final lists = active(filters);
    return [
      for (final i in ingredients)
        if (classifyAll(i, lists).every((m) => m.filter.catchAll)) i,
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

  /// Adds [term] to the list [toId] exactly as typed (cleaned up but not made
  /// singular), even when a form of it is already there ("eggs" next to "egg").
  /// Used when the user chooses "Add anyway".
  static List<IngredientFilter> addExactTerm(List<IngredientFilter> filters, String term, String toId) {
    final t = clean(term);
    if (t.isEmpty) return filters;
    return [
      for (final f in filters)
        f.id == toId && !f.terms.contains(t) ? f.copyWith(terms: [...f.terms, t]) : f,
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

  /// [filters] with [f] added just above Unlisted.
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
