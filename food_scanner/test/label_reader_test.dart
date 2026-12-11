import 'package:flutter_test/flutter_test.dart';
import 'package:food_scanner/services/additives.dart';
import 'package:food_scanner/services/label_reader.dart';
import 'package:food_scanner/services/scoring.dart';

void main() {
  test('ingredients are cut out of the label text', () {
    const raw = 'Net wt 8 oz\nINGREDIENTS: Enriched flour (wheat flour,\nniacin), sugar, palm oil, '
        'contains 2% or less of salt, sodium benzoate, red 40.\nCONTAINS: WHEAT, MILK.\nDistributed by Acme';
    final ing = LabelReader.extractIngredients(raw);
    expect(ing, startsWith('Enriched flour'));
    expect(ing, contains('red 40'));
    expect(ing, contains('2% or less'));
    expect(ing, isNot(contains('CONTAINS')));
    expect(LabelReader.additiveTags(ing), containsAll(['en:e211', 'en:e129']));
    expect(LabelReader.allergenTags(ing), contains('en:gluten'));
    expect(LabelReader.analysisTags(ing), contains('en:palm-oil'));
  });

  test('US nutrition facts are read per serving and scaled to 100 g', () {
    const raw = 'Nutrition Facts\n8 servings per container\nServing size 2/3 cup (55g)\n'
        'Amount per serving\nCalories 230\nTotal Fat 8g 10%\nSaturated Fat 1g 5%\nTrans Fat Og\n'
        'Sodium 160mg 7%\nTotal Carbohydrate 37g 13%\nDietary Fiber 4g 14%\nTotal Sugars 12g\n'
        'Includes 10g Added Sugars 20%\nProtein 3g';
    final n = LabelReader.parseNutrition(raw);
    expect(n.per100g, isFalse);
    expect(n.servingGrams, 55);
    expect(n.values['energy-kcal'], 230);
    expect(n.values['fat'], 8);
    expect(n.values['saturated-fat'], 1);
    expect(n.values['sugars'], 12);
    expect(n.values['fiber'], 4);
    expect(n.values['proteins'], 3);
    expect(n.values['sodium'], closeTo(0.16, 1e-9));

    final p = LabelReader.buildProduct(name: '', ingredients: 'oats, sugar', nutrition: n);
    expect(p.per100('sugars'), closeTo(12 * 100 / 55, 0.01));
    expect(p.perServing('sugars'), 12);
    expect(scoreProduct(p).hasNutritionData, isTrue);
  });

  test('EU per 100 g labels', () {
    final n = LabelReader.parseNutrition('Nutrition per 100g\nEnergy 1046kJ / 250kcal\nFat 3.5g\n'
        'of which saturates 0,8g\nof which sugars 1.2g\nFibre 6g\nProtein 9g\nSalt 1.1g');
    expect(n.per100g, isTrue);
    expect(n.values['energy-kcal'], 250);
    expect(n.values['saturated-fat'], 0.8);
    expect(n.values['salt'], 1.1);
  });

  test('ingredients-only product still gets a score', () {
    final p = LabelReader.buildProduct(name: 'Jerky', ingredients: 'beef, salt, sodium nitrite');
    final s = scoreProduct(p);
    expect(s.score, lessThanOrEqualTo(49)); // nitrite is high concern
    expect(p.analysis, contains('en:non-vegetarian'));
  });

  test('additives have plain names and sub-types show once', () {
    final a = lookupAdditives(['en:e336', 'en:e336i', 'en:e332', 'en:e9999']);
    expect(a.map((x) => x.code), unorderedEquals(['E9999', 'E336', 'E332']));
    expect(a.first.code, 'E9999'); // not rated sorts as low concern, above no concern
    final tartar = a.firstWhere((x) => x.code == 'E336');
    expect(tartar.name, contains('cream of tartar'));
    expect(tartar.risk, Risk.none);
    expect(tartar.risk.label, 'No concern');
    expect(a.first.known, isFalse);
  });

  test("the user's own additive level wins and changes the score", () {
    final mine = lookupAdditives(['en:e332'], userLevels: {'e332': Risk.high});
    expect(mine.single.risk, Risk.high);
    expect(mine.single.userSet, isTrue);
    expect(mine.single.defaultRisk, Risk.none);
    final p = LabelReader.buildProduct(name: 'x', ingredients: 'water, potassium citrate');
    expect(scoreProduct(p, additiveLevels: {'e332': Risk.high}).score,
        lessThan(scoreProduct(p).score));
  });

  test('only the ingredients section is read from a photo', () {
    // Heading, then nutrition, weight, maker, website and marketing text around it.
    const withHeading = 'Nutrition Facts\nServing size 2 cookies (28g)\nCalories 140\n'
        'INGREDIENTS: Whole grain oats, cane sugar, sunflower oil, sea salt. '
        'Baked fresh for you every day in our ovens.\nNET WT 10 OZ (283g)\n'
        'Dist. by Good Foods Co., Austin, TX 78701\nwww.goodfoods.com';
    final a = LabelReader.extractIngredients(withHeading);
    expect(a, 'Whole grain oats, cane sugar, sunflower oil, sea salt');

    // No heading: only the list lines are kept.
    const noHeading = 'Total Fat 8g 10%\nSodium 150mg 7%\n'
        'Water, tomato paste, sugar, vinegar, salt, onion powder\n'
        'Questions? Call 1-800-555-0100\n0 12345 67890 5';
    expect(LabelReader.extractIngredients(noHeading),
        'Water, tomato paste, sugar, vinegar, salt, onion powder');

    // "Contains 2% or less of" stays; the allergen statement doesn't.
    const twoPercent = 'Ingredients: Corn, vegetable oil. Contains 2% or less of: salt, whey. '
        'CONTAINS: MILK.';
    final c = LabelReader.extractIngredients(twoPercent);
    expect(c, contains('2% or less of: salt, whey'));
    expect(c, isNot(contains('MILK')));
  });
}
