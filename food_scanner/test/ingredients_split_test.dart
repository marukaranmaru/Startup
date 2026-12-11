import 'package:flutter_test/flutter_test.dart';
import 'package:food_scanner/models/product.dart';
import 'package:food_scanner/services/ingredient_filters.dart';
import 'package:food_scanner/services/label_reader.dart';

void main() {
  test('short brackets stay with their ingredient', () {
    final l = Product.splitIngredients('Sugar, enriched flour (wheat flour, niacin, reduced iron), eggs, palm oil');
    expect(l, hasLength(4));
    expect(l[1], 'enriched flour (wheat flour, niacin, reduced iron)');
  });

  test('a bracket that never closes is still split at its commas', () {
    expect(Product.splitIngredients('Cake (sugar, flour, eggs, oil, salt'),
        ['Cake', 'sugar', 'flour', 'eggs', 'oil', 'salt']);
  });

  test('a long sub-list is split into its ingredients', () {
    expect(Product.splitIngredients('Cake (sugar, flour, eggs, oil), water'),
        ['Cake', 'sugar', 'flour', 'eggs', 'oil', 'water']);
  });

  test('"contains 2% or less of" is dropped from the ingredient', () {
    expect(Product.splitIngredients('water, contains 2% or less of salt, yeast'), ['water', 'salt', 'yeast']);
  });

  test('empty English ingredients do not hide the main text', () {
    expect(Product.fromOff({'ingredients_text_en': '', 'ingredients_text': 'a, b'}).ingredientsText, 'a, b');
    expect(
        Product.fromOff({
          'ingredients': [
            {'text': 'x'},
            {'text': 'y'},
          ]
        }).ingredientsText,
        'x, y');
  });

  test('declared allergens land in the user lists', () {
    final p = Product.fromOff({
      'ingredients_text': 'flour, sugar',
      'allergens_tags': ['en:eggs'],
    });
    expect(p.listItems, contains('Eggs (allergen)'));
    expect(IngredientFilters.classify('Eggs (allergen)', IngredientFilters.defaults()).filter.id, 'egg');
    final named = Product.fromOff({
      'ingredients_text': 'flour, whole eggs',
      'allergens_tags': ['en:eggs'],
    });
    expect(named.allergenItems, isEmpty);
  });

  test('the Contains statement on a photo is read', () {
    const raw = 'INGREDIENTS: flour, sugar.\nCONTAINS: EGGS, MILK.\nDistributed by Acme';
    expect(LabelReader.extractContains(raw), 'EGGS, MILK');
    expect(LabelReader.extractContains('water, contains 2% or less of salt'), '');
    final p = LabelReader.buildProduct(
        name: 'Cake', ingredients: LabelReader.extractIngredients(raw), contains: 'EGGS, MILK');
    expect(p.allergens, containsAll(['en:eggs', 'en:milk']));
    expect(p.listItems, contains('Eggs (allergen)'));
  });

  test('the Contains section lists each allergen', () {
    final p = LabelReader.buildProduct(name: 'Cake', ingredients: 'flour, sugar', contains: 'eggs, milk and soy');
    expect(p.containsText, 'eggs, milk and soy');
    expect(p.containsList, ['Eggs', 'Milk', 'Soy']);
    final off = Product.fromOff({'product_name': 'X', 'allergens_tags': ['en:eggs', 'en:milk']});
    expect(off.containsList, ['Eggs', 'Milk']);
    expect(Product.fromOff({'product_name': 'Y'}).containsList, isEmpty);
  });
}
