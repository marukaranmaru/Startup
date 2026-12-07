import 'ingredient_filters.dart';

/// Ready-made ingredient lists people can add with one tap (My ingredient lists >
/// Templates). They are starting points: once added, the copy is the user's own to
/// edit. Not religious or medical rulings; labels don't always say where an
/// ingredient (e.g. gelatin, mono- and diglycerides) comes from.
class ListTemplate {
  final String name;
  final String about;
  final int color;
  final List<String> terms;
  const ListTemplate(this.name, this.about, this.color, this.terms);

  IngredientFilter toFilter(List<IngredientFilter> existing) =>
      IngredientFilters.newList(existing, name).copyWith(color: color, terms: terms);
}

class ListTemplates {
  static const all = <ListTemplate>[
    ListTemplate('Gluten', 'Wheat, barley, rye and things made from them.', 0xFFB7791F, [
      'wheat', 'wheat flour', 'whole wheat', 'durum', 'semolina', 'spelt', 'farro', 'kamut', 'einkorn',
      'emmer', 'barley', 'barley malt', 'malt', 'malt extract', 'malt vinegar', 'rye', 'triticale',
      'bulgur', 'couscous', 'seitan', 'wheat gluten', 'vital wheat gluten', 'gluten', 'graham flour',
      'bread crumbs', 'breadcrumbs', 'brewer\'s yeast', 'wheat starch', 'oats',
    ]),
    ListTemplate('Not halal', 'Pork, alcohol and animal ingredients that are often not halal.', 0xFF00897B, [
      'pork', 'bacon', 'ham', 'lard', 'pepperoni', 'salami', 'prosciutto', 'chorizo', 'pancetta',
      'gelatin', 'gelatine', 'alcohol', 'ethanol', 'wine', 'beer', 'rum', 'brandy', 'whiskey', 'bourbon',
      'liqueur', 'sherry', 'mirin', 'vanilla extract', 'carmine', 'cochineal', 'rennet', 'animal rennet',
      'l-cysteine', 'pepsin', 'blood', 'mono- and diglycerides',
    ]),
    ListTemplate('Not Jain', 'Meat, fish, eggs, honey, root vegetables, onion, garlic, mushrooms.', 0xFF8E44AD, [
      'meat', 'beef', 'pork', 'chicken', 'fish', 'egg', 'gelatin', 'honey', 'onion', 'garlic', 'shallot',
      'leek', 'scallion', 'chives', 'potato', 'potato starch', 'sweet potato', 'carrot', 'beet', 'beetroot',
      'radish', 'turnip', 'ginger', 'turmeric root', 'yam', 'cassava', 'tapioca', 'mushroom', 'yeast',
      'alcohol', 'wine', 'rennet', 'carmine',
    ]),
    ListTemplate('Onion & garlic', 'For satvik, Jain-style or low-FODMAP cooking.', 0xFFD81B60, [
      'onion', 'onion powder', 'garlic', 'garlic powder', 'shallot', 'leek', 'scallion', 'green onion',
      'chives', 'asafoetida',
    ]),
    ListTemplate('Artificial colours', 'Synthetic food dyes.', 0xFFE0453A, [
      'red 40', 'red 3', 'yellow 5', 'yellow 6', 'blue 1', 'blue 2', 'green 3', 'allura red', 'tartrazine',
      'sunset yellow', 'brilliant blue', 'indigo carmine', 'erythrosine', 'fd&c', 'artificial color',
      'artificial colour', 'caramel color',
    ]),
    ListTemplate('Artificial sweeteners', 'Low- and no-calorie sweeteners.', 0xFF3B82F6, [
      'aspartame', 'sucralose', 'acesulfame', 'acesulfame potassium', 'saccharin', 'neotame', 'advantame',
      'cyclamate', 'sorbitol', 'maltitol', 'xylitol', 'erythritol',
    ]),
    ListTemplate('Seed oils', 'Refined seed and vegetable oils.', 0xFFF29A2E, [
      'canola oil', 'rapeseed oil', 'soybean oil', 'corn oil', 'cottonseed oil', 'sunflower oil',
      'safflower oil', 'grapeseed oil', 'rice bran oil', 'vegetable oil', 'peanut oil',
    ]),
    ListTemplate('Nuts & peanuts', 'Common nut allergens. Always check the label\'s "Contains" line too.', 0xFF546E7A, [
      'peanut', 'almond', 'cashew', 'walnut', 'pecan', 'pistachio', 'hazelnut', 'macadamia', 'brazil nut',
      'pine nut', 'nut butter', 'praline', 'marzipan', 'nougat',
    ]),
    ListTemplate('Soy', 'Soy and soy-based ingredients.', 0xFF7CC242, [
      'soy', 'soya', 'soybean', 'soy lecithin', 'soy protein', 'tofu', 'edamame', 'miso', 'tempeh',
      'soy sauce', 'tamari', 'textured vegetable protein',
    ]),
  ];
}
