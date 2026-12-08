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
  /// Section on the templates screen: [ListTemplates.allergies], [ListTemplates.faith] or [ListTemplates.health].
  final String group;
  const ListTemplate(this.name, this.about, this.color, this.terms, {this.group = ListTemplates.health});

  /// A new list from this template. [n] keeps ids unique when several are added at once.
  IngredientFilter toFilter(List<IngredientFilter> existing, {int n = 0}) {
    final f = IngredientFilters.newList(existing, name);
    return IngredientFilter(
        id: n == 0 ? f.id : '${f.id}_$n', name: name, color: color, terms: terms, alertLevel: AlertLevel.alert);
  }

  /// True if the user already has a list with this name.
  bool addedIn(List<IngredientFilter> lists) =>
      lists.any((f) => f.name.trim().toLowerCase() == name.toLowerCase());
}

class ListTemplates {
  static const allergies = 'Allergies (the 9 major US allergens)';
  static const faith = 'Religion & diet';
  static const health = 'Health & lifestyle';
  static const groups = [allergies, faith, health];

  static List<ListTemplate> inGroup(String g) => [for (final t in all) if (t.group == g) t];

  static const all = <ListTemplate>[
    // ---- Allergies: one list per major allergen (FDA "big 9"), so an ingredient
    // can be in a diet list (e.g. Dairy) and an allergy list (Milk) at once.
    ListTemplate('Milk', 'Milk allergy: milk and everything made from it, including hidden names like whey and casein.', 0xFF3B82F6, [
      'milk', 'skim milk', 'nonfat milk', 'whole milk', 'milkfat', 'milk fat', 'milk powder', 'milk solids',
      'milk protein', 'butter', 'butterfat', 'butter oil', 'buttermilk', 'cream', 'sour cream', 'cheese',
      'whey', 'whey protein', 'casein', 'caseinate', 'sodium caseinate', 'calcium caseinate', 'lactose',
      'lactalbumin', 'lactoglobulin', 'yogurt', 'yoghurt', 'ghee', 'curd', 'paneer', 'kefir', 'custard',
      'condensed milk', 'evaporated milk', 'half and half', 'recaldent',
    ], group: allergies),
    ListTemplate('Eggs', 'Egg allergy: eggs and egg-based ingredients.', 0xFFF29A2E, [
      'egg', 'egg white', 'egg yolk', 'whole egg', 'dried egg', 'egg powder', 'albumen', 'albumin',
      'ovalbumin', 'lysozyme', 'livetin', 'ovomucoid', 'mayonnaise', 'meringue', 'eggnog',
    ], group: allergies),
    ListTemplate('Fish', 'Fish allergy: finned fish and fish-based ingredients.', 0xFF00897B, [
      'fish', 'tuna', 'salmon', 'cod', 'pollock', 'haddock', 'anchovy', 'anchovies', 'sardine', 'mackerel',
      'tilapia', 'catfish', 'trout', 'halibut', 'herring', 'bass', 'fish sauce', 'fish oil', 'fish gelatin',
      'worcestershire sauce', 'surimi', 'caesar dressing',
    ], group: allergies),
    ListTemplate('Shellfish', 'Shellfish allergy: crustaceans and molluscs.', 0xFFD81B60, [
      'shellfish', 'shrimp', 'prawn', 'crab', 'lobster', 'crayfish', 'crawfish', 'krill', 'oyster', 'clam',
      'mussel', 'scallop', 'squid', 'calamari', 'octopus', 'oyster sauce', 'glucosamine',
    ], group: allergies),
    ListTemplate('Tree nuts', 'Tree nut allergy. Always check the label\'s "Contains" line too.', 0xFF546E7A, [
      'almond', 'cashew', 'walnut', 'pecan', 'pistachio', 'hazelnut', 'filbert', 'macadamia', 'brazil nut',
      'pine nut', 'chestnut', 'nut butter', 'nut oil', 'praline', 'marzipan', 'nougat', 'gianduja',
      'almond milk', 'cashew milk',
    ], group: allergies),
    ListTemplate('Peanuts', 'Peanut allergy: peanuts and peanut-based ingredients.', 0xFFB7791F, [
      'peanut', 'peanuts', 'peanut butter', 'peanut oil', 'peanut flour', 'groundnut', 'arachis oil',
      'monkey nut', 'beer nuts',
    ], group: allergies),
    ListTemplate('Wheat', 'Wheat allergy: wheat in all its forms (for gluten, use the Gluten list).', 0xFFF2C12E, [
      'wheat', 'wheat flour', 'whole wheat', 'enriched flour', 'durum', 'semolina', 'spelt', 'farro',
      'kamut', 'einkorn', 'emmer', 'bulgur', 'couscous', 'seitan', 'wheat gluten', 'vital wheat gluten',
      'wheat starch', 'wheat germ', 'wheat bran', 'graham flour', 'bread crumbs', 'breadcrumbs', 'farina',
      'matzo', 'cracker meal',
    ], group: allergies),
    ListTemplate('Soy', 'Soy allergy: soy and soy-based ingredients.', 0xFF7CC242, [
      'soy', 'soya', 'soybean', 'soy lecithin', 'soy protein', 'soy flour', 'tofu', 'edamame', 'miso',
      'tempeh', 'natto', 'soy sauce', 'shoyu', 'tamari', 'textured vegetable protein', 'soy milk',
    ], group: allergies),
    ListTemplate('Sesame', 'Sesame allergy (a major US allergen since 2023).', 0xFF8E44AD, [
      'sesame', 'sesame seed', 'sesame oil', 'sesame flour', 'tahini', 'tahina', 'halvah', 'halva',
      'benne', 'gingelly', 'til', 'hummus', 'za\'atar',
    ], group: allergies),

    ListTemplate('Gluten', 'Wheat, barley, rye and things made from them.', 0xFFB7791F, [
      'wheat', 'wheat flour', 'whole wheat', 'durum', 'semolina', 'spelt', 'farro', 'kamut', 'einkorn',
      'emmer', 'barley', 'barley malt', 'malt', 'malt extract', 'malt vinegar', 'rye', 'triticale',
      'bulgur', 'couscous', 'seitan', 'wheat gluten', 'vital wheat gluten', 'gluten', 'graham flour',
      'bread crumbs', 'breadcrumbs', 'brewer\'s yeast', 'wheat starch', 'oats',
    ]),
    ListTemplate('Not halal', 'Pork, alcohol, blood and animal ingredients that are often not halal (gelatin, rennet, enzymes).', 0xFF00897B, group: faith, [
      'pork', 'bacon', 'ham', 'lard', 'pepperoni', 'salami', 'prosciutto', 'chorizo', 'pancetta',
      'gelatin', 'gelatine', 'alcohol', 'ethanol', 'wine', 'beer', 'rum', 'brandy', 'whiskey', 'bourbon',
      'liqueur', 'sherry', 'mirin', 'vanilla extract', 'carmine', 'cochineal', 'rennet', 'animal rennet',
      'l-cysteine', 'pepsin', 'blood', 'mono- and diglycerides',
    ]),
    ListTemplate('Not Jain', 'Meat, fish, eggs, honey, root vegetables, onion, garlic, mushrooms.', 0xFF8E44AD, group: faith, [
      'meat', 'beef', 'pork', 'chicken', 'fish', 'egg', 'gelatin', 'honey', 'onion', 'garlic', 'shallot',
      'leek', 'scallion', 'chives', 'potato', 'potato starch', 'sweet potato', 'carrot', 'beet', 'beetroot',
      'radish', 'turnip', 'ginger', 'turmeric root', 'yam', 'cassava', 'tapioca', 'mushroom', 'yeast',
      'alcohol', 'wine', 'rennet', 'carmine',
    ]),
    ListTemplate('Onion & garlic', 'For satvik, Jain-style or low-FODMAP cooking.', 0xFFD81B60, group: faith, [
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
  ];
}
