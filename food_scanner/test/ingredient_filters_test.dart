import 'package:flutter_test/flutter_test.dart';
import 'package:food_scanner/services/ingredient_filters.dart';

void main() {
  final d = IngredientFilters.defaults();
  String listOf(String ingredient, [List<IngredientFilter>? f]) =>
      IngredientFilters.classify(ingredient, f ?? d).filter.name;

  test('default lists', () {
    expect(listOf('Chicken broth'), 'Non-veg');
    expect(listOf('Whole eggs'), 'Egg');
    expect(listOf('Nonfat milk'), 'Dairy');
    expect(listOf('Wheat flour'), 'Vegan');
    expect(listOf('Honey'), 'Vegetarian');
    expect(listOf('Peanut butter'), 'Vegan'); // not dairy butter
    expect(listOf('Cocoa butter'), 'Vegan');
    expect(listOf('Eggplant'), 'Vegan');
    expect(listOf('Milk chocolate (sugar, cocoa butter, milk)'), 'Dairy');
    expect(listOf('Seasoning (salt, chicken fat, onion)'), 'Non-veg');
  });

  test('moving egg changes only that list', () {
    final toVeg = IngredientFilters.moveTerm(d, 'egg', 'vegetarian');
    expect(listOf('Eggs', toVeg), 'Vegetarian');
    expect(toVeg.firstWhere((f) => f.id == 'egg').terms, isNot(contains('egg')));
    final toNonVeg = IngredientFilters.moveTerm(d, 'egg', 'nonveg');
    expect(listOf('Eggs', toNonVeg), 'Non-veg');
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
    expect(groups.map((g) => g.$1.name), ['Dairy', 'Onion & garlic', 'Vegan']);
  });

  test('saved lists round trip', () {
    final back = IngredientFilters.decode(IngredientFilters.encode(d))!;
    expect(back.map((f) => f.name), d.map((f) => f.name));
    expect(back.last.catchAll, isTrue);
    expect(IngredientFilters.resetList(IngredientFilters.moveTerm(d, 'egg', 'vegetarian'), 'egg')
        .firstWhere((f) => f.id == 'egg').terms, contains('egg'));
  });
}
