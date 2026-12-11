import 'package:flutter_test/flutter_test.dart';
import 'package:food_scanner/services/ingredient_filters.dart';

void main() {
  final d = IngredientFilters.defaults();
  String listOf(String ingredient, [List<IngredientFilter>? f]) =>
      IngredientFilters.classify(ingredient, f ?? d).filter.name;

  test('default lists', () {
    expect(listOf('Chicken broth'), 'Non-Veg');
    expect(listOf('Whole eggs'), 'Egg');
    expect(listOf('Nonfat milk'), 'Dairy');
    expect(listOf('Wheat flour'), 'Vegan');
    expect(listOf('Honey'), 'Vegetarian');
    expect(listOf('Peanut butter'), 'Vegan'); // not dairy butter
    expect(listOf('Cocoa butter'), 'Vegan');
    expect(listOf('Eggplant'), 'Vegan');
    expect(listOf('Milk chocolate (sugar, cocoa butter, milk)'), 'Dairy');
    expect(listOf('Natural flavor'), 'New/Unlisted'); // not assumed vegan
    expect(listOf('Chicken broth (water, salt)'), 'Non-Veg');
    expect(IngredientFilters.classifyAll('Chicken broth (water, salt)', d).map((m) => m.filter.name), ['Non-Veg']);
    expect(listOf('Seasoning (salt, chicken fat, onion)'), 'Non-Veg');
  });

  test('moving egg changes only that list', () {
    final toVeg = IngredientFilters.moveTerm(d, 'egg', 'vegetarian');
    expect(listOf('Eggs', toVeg), 'Vegetarian');
    expect(toVeg.firstWhere((f) => f.id == 'egg').terms, isNot(contains('egg')));
    final toNonVeg = IngredientFilters.moveTerm(d, 'egg', 'nonveg');
    expect(listOf('Eggs', toNonVeg), 'Non-Veg');
    expect(listOf('Egg yolk', toNonVeg), 'Egg'); // the longer phrase still in Egg
  });

  test('own lists and order', () {
    final own = [
      ...d.take(4),
      const IngredientFilter(id: 'c1', name: 'Onion & garlic', color: 0xFF8E44AD, terms: ['onion', 'garlic']),
      d.last,
    ];
    expect(listOf('Dehydrated onion', own), 'Onion & garlic');
    final groups = IngredientFilters.group(['sugar', 'garlic powder', 'whey'], own);
    expect(groups.map((g) => g.$1.name), ['Dairy', 'Onion & garlic']); // no Vegan list here; Unlisted is Silent
  });

  test('saved lists round trip', () {
    final back = IngredientFilters.decode(IngredientFilters.encode(d))!;
    expect(back.map((f) => f.name), d.map((f) => f.name));
    expect(back.last.catchAll, isTrue);
    expect(IngredientFilters.resetList(IngredientFilters.moveTerm(d, 'egg', 'vegetarian'), 'egg')
        .firstWhere((f) => f.id == 'egg').terms, contains('egg'));
  });

  test('an ingredient can be in several lists', () {
    final own = IngredientFilters.withList(
        d, const IngredientFilter(id: 'c1', name: 'Avoid', color: 0xFF8E44AD, terms: []));
    // Copy keeps it in Dairy and adds it to Avoid.
    final copied = IngredientFilters.copyTerm(own, 'whey', 'c1');
    expect(IngredientFilters.listsWith(copied, 'whey').map((f) => f.name), ['Dairy', 'Avoid']);
    final groups = IngredientFilters.group(['Whey protein', 'sugar'], copied);
    expect(groups.map((g) => g.$1.name), ['Dairy', 'Vegan', 'Avoid']);
    // classify still picks the first list.
    expect(listOf('Whey protein', copied), 'Dairy');

    // Move from Avoid takes it out of Avoid only.
    final moved = IngredientFilters.moveTerm(copied, 'whey', 'vegetarian', fromId: 'c1');
    expect(IngredientFilters.listsWith(moved, 'whey').map((f) => f.name), ['Dairy', 'Vegetarian']);

    // A compound ingredient is not put in Vegan just because of "cocoa butter".
    expect(IngredientFilters.classifyAll('Milk chocolate (sugar, cocoa butter, milk)', d).map((m) => m.filter.name),
        ['Dairy']);
    // Copying sugar from Vegan keeps it in Vegan.
    final sugar = IngredientFilters.copyTerm(own, 'sugar', 'c1');
    expect(IngredientFilters.classifyAll('Sugar', sugar).map((m) => m.filter.name), ['Vegan', 'Avoid']);
  });

  test('old lists with Vegan as the catch-all are converted', () {
    final old = IngredientFilters.decode('[{"id":"veg","name":"Vegan","color":1,"terms":["tofu skin"],"catch_all":true}]')!;
    expect(old.map((f) => f.name), ['Vegan', 'New/Unlisted']);
    expect(old.first.catchAll, isFalse);
    expect(old.first.terms, containsAll(['tofu skin', 'sugar']));
    expect(old.last.catchAll, isTrue);
  });

  test('Unlisted has an alert level and starts Silent', () {
    expect(d.last.silent, isTrue);
    final ingredients = ['Natural flavor', 'Whey'];
    // Silent: unnamed ingredients are hidden, not pushed into another list.
    expect(IngredientFilters.group(ingredients, IngredientFilters.active(d)).map((g) => g.$1.name), ['Dairy']);
    final alerting = [for (final f in d) f.catchAll ? f.copyWith(alertLevel: AlertLevel.alert) : f];
    expect(IngredientFilters.alertsFor(ingredients, alerting).map((g) => g.$1.name), ['New/Unlisted']);
  });

  test('words are saved as their singular', () {
    expect(IngredientFilters.canonical(' Eggs '), 'egg');
    expect(IngredientFilters.canonical('Tomatoes'), 'tomato');
    expect(IngredientFilters.canonical('berries'), 'berry');
    expect(IngredientFilters.canonical('Egg Whites'), 'egg white');
    expect(IngredientFilters.canonical('molasses'), 'molasses');
    expect(IngredientFilters.canonical('cookies'), 'cookie');
    expect(listOf('Blueberries', IngredientFilters.copyTerm(d, 'blueberries', 'nonveg')), 'Non-Veg');
    expect(IngredientFilters.existing(['egg'], 'EGGS'), 'egg');
  });

  test('search shows every list with the ingredient', () {
    final copied = IngredientFilters.copyTerm(d, 'egg', 'vegetarian');
    final found = IngredientFilters.search(copied, 'Egg');
    expect(found.map((r) => r.$1.name), ['Egg', 'Vegetarian', 'Vegan']); // Vegan: eggplant
    expect(found.first.$2.first, 'egg'); // exact match first
    expect(IngredientFilters.search(d, 'xyz'), isEmpty);
  });

  test('scan ingredients: on your lists vs not', () {
    final items = ['Whole eggs', 'Sugar', 'Natural flavor', 'Milk', 'Honey'];
    final groups = IngredientFilters.onLists(items, d);
    expect(groups.map((g) => g.$1.name), ['Egg', 'Dairy', 'Vegetarian', 'Vegan']);
    expect(groups.any((g) => g.$1.catchAll), isFalse);
    expect(IngredientFilters.notOnLists(items, d), ['Natural flavor']);

    // A Silent list doesn't count as being on your lists.
    final silentEgg = [
      for (final f in d) f.id == 'egg' ? f.copyWith(alertLevel: AlertLevel.silent) : f,
    ];
    expect(IngredientFilters.onLists(items, silentEgg).map((g) => g.$1.name), isNot(contains('Egg')));
    expect(IngredientFilters.notOnLists(items, silentEgg), containsAll(['Whole eggs', 'Natural flavor']));
  });

  test('a word removed from its only list goes to Unlisted', () {
    List<String> termsOf(List<IngredientFilter> f, String id) => f.firstWhere((x) => x.id == id).terms;

    // "honey" is only in Vegetarian: removing it moves it to Unlisted.
    final r = IngredientFilters.removeTerm(d, 'vegetarian', 'honey');
    expect(termsOf(r, 'vegetarian'), isNot(contains('honey')));
    expect(termsOf(r, IngredientFilters.unlistedId), ['honey']);
    expect(listOf('Honey', r), 'New/Unlisted');

    // In two lists: removed from one, stays in the other, not added to Unlisted.
    final two = IngredientFilters.copyTerm(d, 'honey', 'egg');
    final r2 = IngredientFilters.removeTerm(two, 'vegetarian', 'honey');
    expect(termsOf(r2, 'egg'), contains('honey'));
    expect(termsOf(r2, IngredientFilters.unlistedId), isEmpty);

    // Words can't be removed from Unlisted itself.
    expect(IngredientFilters.removeTerm(r, IngredientFilters.unlistedId, 'honey'), same(r));

    // Adding it to a list again takes it out of Unlisted (on save).
    final back = IngredientFilters.normalise(IngredientFilters.copyTerm(r, 'honey', 'egg'));
    expect(termsOf(back, IngredientFilters.unlistedId), isEmpty);
    expect(listOf('Honey', back), 'Egg');

    // Survives saving and loading.
    final loaded = IngredientFilters.decode(IngredientFilters.encode(IngredientFilters.normalise(r)))!;
    expect(termsOf(loaded, IngredientFilters.unlistedId), ['honey']);
  });

  test('deleting a list moves its only-here words to Unlisted', () {
    final withMilk = IngredientFilters.copyTerm(d, 'milk', 'vegetarian');
    final r = IngredientFilters.deleteList(withMilk, 'vegetarian');
    expect(r.any((f) => f.id == 'vegetarian'), isFalse);
    final unlisted = r.firstWhere((f) => f.catchAll).terms;
    expect(unlisted, containsAll(['honey', 'beeswax']));
    expect(unlisted, isNot(contains('milk'))); // still in Dairy
  });

  test('a built-in list can be deleted and stays deleted after saving', () {
    final r = IngredientFilters.deleteList(d, 'egg');
    final loaded = IngredientFilters.decode(IngredientFilters.encode(IngredientFilters.normalise(r)))!;
    expect(loaded.any((f) => f.id == 'egg'), isFalse);
    expect(loaded.firstWhere((f) => f.catchAll).terms, containsAll(['egg', 'albumen']));
    expect(listOf('Whole eggs', loaded), 'New/Unlisted');
    // Unlisted itself can't be deleted.
    expect(IngredientFilters.deleteList(d, IngredientFilters.unlistedId), same(d));
  });

  test('own list word shows inside a longer phrase from another list', () {
    final lists = [
      ...d,
      const IngredientFilter(id: 'c9', name: 'Sugars', color: 0xFF8E44AD, terms: ['sugar']),
    ];
    final names = IngredientFilters.classifyAll('Cane sugar', lists).map((m) => m.filter.name).toList();
    expect(names, containsAll(['Vegan', 'Sugars']));
    expect(IngredientFilters.classifyAll('Sugar', lists).map((m) => m.filter.name), containsAll(['Vegan', 'Sugars']));
    // App lists keep the rule: Dairy's "butter" is not peanut butter.
    expect(IngredientFilters.classifyAll('Peanut butter', d).map((m) => m.filter.name), ['Vegan']);
  });
}
