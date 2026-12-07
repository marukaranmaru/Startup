/// Common food additives (E-numbers) in plain words: what each one is, what it
/// is used for, and a rough level of concern. A starting point, not medical
/// advice: based on general EU/US food-safety assessments; adjust as you like.
enum Risk { none, limited, moderate, high }

extension RiskText on Risk {
  /// Short label shown next to an additive.
  String get label => switch (this) {
        Risk.none => 'No concern',
        Risk.limited => 'Limited concern',
        Risk.moderate => 'Moderate concern',
        Risk.high => 'High concern',
      };

  /// One sentence explaining the level.
  String get meaning => switch (this) {
        Risk.none => 'Considered safe at the amounts used in food.',
        Risk.limited => 'Considered safe in normal amounts; some people may want to limit it.',
        Risk.moderate => 'Allowed, but some studies raise questions. Better to limit it.',
        Risk.high => 'Linked to health concerns in studies. Best avoided.',
      };

  static Risk? parse(String? s) {
    for (final r in Risk.values) {
      if (r.name == s) return r;
    }
    return null;
  }
}

class AdditiveInfo {
  final String code; // "E336"
  final String name; // "Potassium tartrates (cream of tartar)"
  final String purpose; // "Acidity regulator"
  final Risk risk;
  final String note; // one line in plain words
  /// False for E-numbers that are not in our table yet.
  final bool known;
  /// The level the app gives it; differs from [risk] when the user changed it.
  final Risk? defaultRisk;
  const AdditiveInfo(this.code, this.name, this.purpose, this.risk, this.note,
      {this.known = true, this.defaultRisk});

  /// Key used for the user's own levels, e.g. "e332".
  String get key => code.toLowerCase();

  /// True when the user set their own level for this additive.
  bool get userSet => defaultRisk != null && defaultRisk != risk;

  AdditiveInfo withRisk(Risk r) =>
      AdditiveInfo(code, name, purpose, r, note, known: known, defaultRisk: defaultRisk ?? risk);

  /// "E336 · Potassium tartrates (cream of tartar)"
  String get title => '$code · $name';
}

const _n = Risk.none, _l = Risk.limited, _m = Risk.moderate, _h = Risk.high;

const _table = <String, AdditiveInfo>{
  // ---- Colours ----
  'e100': AdditiveInfo('E100', 'Curcumin (turmeric)', 'Colour', _n, 'Natural yellow colour from turmeric.'),
  'e101': AdditiveInfo('E101', 'Riboflavin (vitamin B2)', 'Colour', _n, 'Yellow colour; it is a vitamin.'),
  'e102': AdditiveInfo('E102', 'Tartrazine (Yellow 5)', 'Colour', _m, 'Synthetic yellow dye; may affect activity and attention in children.'),
  'e104': AdditiveInfo('E104', 'Quinoline yellow', 'Colour', _m, 'Synthetic yellow dye; may affect activity and attention in children.'),
  'e110': AdditiveInfo('E110', 'Sunset yellow (Yellow 6)', 'Colour', _m, 'Synthetic orange dye; may affect activity and attention in children.'),
  'e120': AdditiveInfo('E120', 'Carmine (cochineal)', 'Colour', _l, 'Red colour made from insects; not vegetarian; rare allergies.'),
  'e122': AdditiveInfo('E122', 'Azorubine (carmoisine)', 'Colour', _m, 'Synthetic red dye; may affect activity and attention in children.'),
  'e124': AdditiveInfo('E124', 'Ponceau 4R', 'Colour', _m, 'Synthetic red dye; may affect activity and attention in children.'),
  'e127': AdditiveInfo('E127', 'Erythrosine (Red 3)', 'Colour', _h, 'Synthetic red dye; linked to thyroid tumours in animals; banned in US food from 2027.'),
  'e129': AdditiveInfo('E129', 'Allura red (Red 40)', 'Colour', _m, 'Synthetic red dye; may affect activity and attention in children.'),
  'e131': AdditiveInfo('E131', 'Patent blue V', 'Colour', _l, 'Synthetic blue dye; rare allergic reactions.'),
  'e132': AdditiveInfo('E132', 'Indigo carmine (Blue 2)', 'Colour', _l, 'Synthetic blue dye.'),
  'e133': AdditiveInfo('E133', 'Brilliant blue (Blue 1)', 'Colour', _l, 'Synthetic blue dye.'),
  'e140': AdditiveInfo('E140', 'Chlorophylls', 'Colour', _n, 'Natural green colour from plants.'),
  'e141': AdditiveInfo('E141', 'Copper chlorophylls', 'Colour', _n, 'Green colour made from chlorophyll.'),
  'e150': AdditiveInfo('E150', 'Caramel colour', 'Colour', _l, 'Brown colour made by heating sugar.'),
  'e150a': AdditiveInfo('E150a', 'Plain caramel', 'Colour', _n, 'Brown colour made by heating sugar.'),
  'e150b': AdditiveInfo('E150b', 'Caustic sulphite caramel', 'Colour', _l, 'Brown colour made from sugar with sulphites.'),
  'e150c': AdditiveInfo('E150c', 'Ammonia caramel', 'Colour', _m, 'Brown colour; can contain 4-MEI, a possible carcinogen.'),
  'e150d': AdditiveInfo('E150d', 'Sulphite ammonia caramel', 'Colour', _m, 'Brown colour used in colas; can contain 4-MEI, a possible carcinogen.'),
  'e153': AdditiveInfo('E153', 'Vegetable carbon', 'Colour', _l, 'Black colour made from charred plants.'),
  'e160a': AdditiveInfo('E160a', 'Beta-carotene', 'Colour', _n, 'Orange colour; the body turns it into vitamin A.'),
  'e160b': AdditiveInfo('E160b', 'Annatto', 'Colour', _l, 'Natural orange colour from seeds; rare allergies.'),
  'e160c': AdditiveInfo('E160c', 'Paprika extract', 'Colour', _n, 'Natural red-orange colour from paprika.'),
  'e160d': AdditiveInfo('E160d', 'Lycopene', 'Colour', _n, 'Natural red colour, as in tomatoes.'),
  'e162': AdditiveInfo('E162', 'Beetroot red', 'Colour', _n, 'Natural red colour from beetroot.'),
  'e163': AdditiveInfo('E163', 'Anthocyanins', 'Colour', _n, 'Natural purple-red colour from fruit and vegetables.'),
  'e170': AdditiveInfo('E170', 'Calcium carbonate', 'Colour / mineral', _n, 'Chalk; adds calcium.'),
  'e171': AdditiveInfo('E171', 'Titanium dioxide', 'Colour', _h, 'White colour; banned in EU food since 2022 over DNA-damage concerns.'),
  'e172': AdditiveInfo('E172', 'Iron oxides', 'Colour', _n, 'Red, yellow or black mineral colours.'),
  // ---- Preservatives ----
  'e200': AdditiveInfo('E200', 'Sorbic acid', 'Preservative', _n, 'Stops mould and yeast; found naturally in some berries.'),
  'e202': AdditiveInfo('E202', 'Potassium sorbate', 'Preservative', _n, 'Stops mould and yeast; well studied.'),
  'e210': AdditiveInfo('E210', 'Benzoic acid', 'Preservative', _m, 'Can form benzene with vitamin C; may trigger asthma or hives.'),
  'e211': AdditiveInfo('E211', 'Sodium benzoate', 'Preservative', _m, 'Can form benzene with vitamin C; linked to hyperactivity in children.'),
  'e212': AdditiveInfo('E212', 'Potassium benzoate', 'Preservative', _m, 'Like sodium benzoate: can form benzene with vitamin C.'),
  'e220': AdditiveInfo('E220', 'Sulphur dioxide', 'Preservative', _m, 'Sulphite; can trigger asthma and allergic reactions.'),
  'e221': AdditiveInfo('E221', 'Sodium sulphite', 'Preservative', _m, 'Sulphite; can trigger asthma and allergic reactions.'),
  'e222': AdditiveInfo('E222', 'Sodium bisulphite', 'Preservative', _m, 'Sulphite; can trigger asthma and allergic reactions.'),
  'e223': AdditiveInfo('E223', 'Sodium metabisulphite', 'Preservative', _m, 'Sulphite; can trigger asthma and allergic reactions.'),
  'e224': AdditiveInfo('E224', 'Potassium metabisulphite', 'Preservative', _m, 'Sulphite; can trigger asthma and allergic reactions.'),
  'e249': AdditiveInfo('E249', 'Potassium nitrite', 'Preservative', _h, 'Used in cured meat; can form cancer-causing nitrosamines.'),
  'e250': AdditiveInfo('E250', 'Sodium nitrite', 'Preservative', _h, 'Used in cured meat; can form cancer-causing nitrosamines.'),
  'e251': AdditiveInfo('E251', 'Sodium nitrate', 'Preservative', _h, 'Turns into nitrite; can form cancer-causing nitrosamines.'),
  'e252': AdditiveInfo('E252', 'Potassium nitrate', 'Preservative', _h, 'Turns into nitrite; can form cancer-causing nitrosamines.'),
  'e260': AdditiveInfo('E260', 'Acetic acid (vinegar)', 'Acidity regulator', _n, 'The acid in vinegar.'),
  'e261': AdditiveInfo('E261', 'Potassium acetate', 'Acidity regulator', _n, 'Salt of vinegar acid.'),
  'e262': AdditiveInfo('E262', 'Sodium acetates', 'Preservative', _n, 'Salt of vinegar acid; adds a vinegar taste.'),
  'e270': AdditiveInfo('E270', 'Lactic acid', 'Acidity regulator', _n, 'Natural acid, as in yogurt.'),
  'e280': AdditiveInfo('E280', 'Propionic acid', 'Preservative', _l, 'Stops mould in bread.'),
  'e281': AdditiveInfo('E281', 'Sodium propionate', 'Preservative', _l, 'Stops mould in bread.'),
  'e282': AdditiveInfo('E282', 'Calcium propionate', 'Preservative', _l, 'Stops mould in bread; some link it to irritability in children.'),
  'e290': AdditiveInfo('E290', 'Carbon dioxide', 'Gas', _n, 'The bubbles in fizzy drinks.'),
  'e296': AdditiveInfo('E296', 'Malic acid', 'Acidity regulator', _n, 'Natural fruit acid, as in apples.'),
  'e297': AdditiveInfo('E297', 'Fumaric acid', 'Acidity regulator', _n, 'Natural acid; adds sourness.'),
  // ---- Antioxidants ----
  'e300': AdditiveInfo('E300', 'Ascorbic acid (vitamin C)', 'Antioxidant', _n, 'Vitamin C; keeps food from browning.'),
  'e301': AdditiveInfo('E301', 'Sodium ascorbate', 'Antioxidant', _n, 'A form of vitamin C.'),
  'e302': AdditiveInfo('E302', 'Calcium ascorbate', 'Antioxidant', _n, 'A form of vitamin C.'),
  'e304': AdditiveInfo('E304', 'Ascorbyl palmitate', 'Antioxidant', _n, 'Fat-soluble vitamin C.'),
  'e306': AdditiveInfo('E306', 'Tocopherols (vitamin E)', 'Antioxidant', _n, 'Vitamin E; keeps oils from going rancid.'),
  'e307': AdditiveInfo('E307', 'Alpha-tocopherol', 'Antioxidant', _n, 'Vitamin E.'),
  'e310': AdditiveInfo('E310', 'Propyl gallate', 'Antioxidant', _m, 'Synthetic antioxidant; possible hormone effects.'),
  'e319': AdditiveInfo('E319', 'TBHQ', 'Antioxidant', _m, 'Synthetic antioxidant for oils; questions over immune effects.'),
  'e320': AdditiveInfo('E320', 'BHA', 'Antioxidant', _h, 'Synthetic antioxidant; possible carcinogen.'),
  'e321': AdditiveInfo('E321', 'BHT', 'Antioxidant', _m, 'Synthetic antioxidant; mixed study results.'),
  'e322': AdditiveInfo('E322', 'Lecithins', 'Emulsifier', _n, 'Usually from soy or sunflower; helps fat and water mix.'),
  'e325': AdditiveInfo('E325', 'Sodium lactate', 'Acidity regulator', _n, 'Salt of lactic acid.'),
  'e326': AdditiveInfo('E326', 'Potassium lactate', 'Acidity regulator', _n, 'Salt of lactic acid.'),
  'e327': AdditiveInfo('E327', 'Calcium lactate', 'Acidity regulator', _n, 'Salt of lactic acid; adds calcium.'),
  'e330': AdditiveInfo('E330', 'Citric acid', 'Acidity regulator', _n, 'Natural acid from citrus fruit.'),
  'e331': AdditiveInfo('E331', 'Sodium citrates', 'Acidity regulator', _n, 'Salt of citric acid; controls sourness.'),
  'e332': AdditiveInfo('E332', 'Potassium citrates', 'Acidity regulator', _n, 'Salt of citric acid; controls sourness.'),
  'e333': AdditiveInfo('E333', 'Calcium citrates', 'Acidity regulator', _n, 'Salt of citric acid; adds calcium.'),
  'e334': AdditiveInfo('E334', 'Tartaric acid', 'Acidity regulator', _n, 'Natural acid from grapes.'),
  'e335': AdditiveInfo('E335', 'Sodium tartrates', 'Acidity regulator', _n, 'Salt of tartaric acid.'),
  'e336': AdditiveInfo('E336', 'Potassium tartrates (cream of tartar)', 'Acidity regulator / raising agent', _n, 'Cream of tartar, from grapes; used in baking.'),
  'e338': AdditiveInfo('E338', 'Phosphoric acid', 'Acidity regulator', _m, 'Gives colas their bite; high intake linked to weaker bones and teeth.'),
  'e339': AdditiveInfo('E339', 'Sodium phosphates', 'Acidity regulator / emulsifier', _l, 'Added phosphate; too much is hard on kidneys and heart.'),
  'e340': AdditiveInfo('E340', 'Potassium phosphates', 'Acidity regulator', _l, 'Added phosphate; too much is hard on kidneys and heart.'),
  'e341': AdditiveInfo('E341', 'Calcium phosphates', 'Raising agent / mineral', _l, 'Added phosphate; also adds calcium.'),
  // ---- Thickeners, gels, emulsifiers ----
  'e400': AdditiveInfo('E400', 'Alginic acid', 'Thickener', _n, 'From seaweed.'),
  'e401': AdditiveInfo('E401', 'Sodium alginate', 'Thickener', _n, 'From seaweed.'),
  'e406': AdditiveInfo('E406', 'Agar', 'Gelling agent', _n, 'Plant-based jelly from seaweed.'),
  'e407': AdditiveInfo('E407', 'Carrageenan', 'Thickener', _m, 'From seaweed; may irritate the gut in some people.'),
  'e410': AdditiveInfo('E410', 'Locust bean gum', 'Thickener', _n, 'From carob seeds.'),
  'e412': AdditiveInfo('E412', 'Guar gum', 'Thickener', _n, 'From guar beans; a kind of fibre.'),
  'e414': AdditiveInfo('E414', 'Gum arabic', 'Thickener', _n, 'From acacia trees; a kind of fibre.'),
  'e415': AdditiveInfo('E415', 'Xanthan gum', 'Thickener', _n, 'Made by fermenting sugar; a kind of fibre.'),
  'e418': AdditiveInfo('E418', 'Gellan gum', 'Thickener', _n, 'Made by fermentation.'),
  'e420': AdditiveInfo('E420', 'Sorbitol', 'Sweetener', _l, 'Sugar alcohol; large amounts cause bloating or diarrhoea.'),
  'e421': AdditiveInfo('E421', 'Mannitol', 'Sweetener', _l, 'Sugar alcohol; large amounts cause bloating or diarrhoea.'),
  'e422': AdditiveInfo('E422', 'Glycerol', 'Humectant', _n, 'Keeps food moist.'),
  'e433': AdditiveInfo('E433', 'Polysorbate 80', 'Emulsifier', _m, 'Synthetic emulsifier; may disturb gut bacteria.'),
  'e440': AdditiveInfo('E440', 'Pectin', 'Gelling agent', _n, 'Natural fibre from fruit; sets jam.'),
  'e450': AdditiveInfo('E450', 'Diphosphates', 'Raising agent', _l, 'Added phosphate; too much is hard on kidneys and heart.'),
  'e451': AdditiveInfo('E451', 'Triphosphates', 'Stabiliser', _l, 'Added phosphate; too much is hard on kidneys and heart.'),
  'e452': AdditiveInfo('E452', 'Polyphosphates', 'Stabiliser', _l, 'Added phosphate; too much is hard on kidneys and heart.'),
  'e460': AdditiveInfo('E460', 'Cellulose', 'Thickener / anti-caking', _n, 'Plant fibre.'),
  'e461': AdditiveInfo('E461', 'Methyl cellulose', 'Thickener', _n, 'Modified plant fibre.'),
  'e464': AdditiveInfo('E464', 'Hydroxypropyl methyl cellulose', 'Thickener', _n, 'Modified plant fibre.'),
  'e466': AdditiveInfo('E466', 'Carboxymethyl cellulose (cellulose gum)', 'Thickener', _m, 'Synthetic emulsifier; may disturb gut bacteria.'),
  'e471': AdditiveInfo('E471', 'Mono- and diglycerides of fatty acids', 'Emulsifier', _l, 'Made from fats; can be animal-based; may contain trans fat traces.'),
  'e472e': AdditiveInfo('E472e', 'DATEM', 'Emulsifier', _l, 'Helps bread dough; generally considered safe.'),
  'e475': AdditiveInfo('E475', 'Polyglycerol esters of fatty acids', 'Emulsifier', _l, 'Made from fats.'),
  'e476': AdditiveInfo('E476', 'Polyglycerol polyricinoleate (PGPR)', 'Emulsifier', _l, 'Used in chocolate; from castor oil.'),
  'e481': AdditiveInfo('E481', 'Sodium stearoyl lactylate', 'Emulsifier', _l, 'Softens bread; generally considered safe.'),
  'e491': AdditiveInfo('E491', 'Sorbitan monostearate', 'Emulsifier', _l, 'Synthetic emulsifier.'),
  // ---- Raising agents, minerals, anti-caking ----
  'e500': AdditiveInfo('E500', 'Sodium carbonates (baking soda)', 'Raising agent', _n, 'Baking soda; makes dough rise.'),
  'e501': AdditiveInfo('E501', 'Potassium carbonates', 'Raising agent', _n, 'Makes dough rise.'),
  'e503': AdditiveInfo('E503', 'Ammonium carbonates', 'Raising agent', _n, 'Makes biscuits rise; gone after baking.'),
  'e504': AdditiveInfo('E504', 'Magnesium carbonates', 'Anti-caking agent', _n, 'Mineral; keeps powders flowing.'),
  'e508': AdditiveInfo('E508', 'Potassium chloride', 'Salt substitute', _n, 'Used instead of some salt.'),
  'e509': AdditiveInfo('E509', 'Calcium chloride', 'Firming agent', _n, 'Keeps vegetables firm; adds calcium.'),
  'e516': AdditiveInfo('E516', 'Calcium sulphate', 'Firming agent', _n, 'Used to set tofu; adds calcium.'),
  'e524': AdditiveInfo('E524', 'Sodium hydroxide', 'Acidity regulator', _n, 'Used in tiny amounts, e.g. for pretzels; neutralised in food.'),
  'e551': AdditiveInfo('E551', 'Silicon dioxide (silica)', 'Anti-caking agent', _l, 'Keeps powders flowing; nanoparticle forms under review.'),
  'e554': AdditiveInfo('E554', 'Sodium aluminium silicate', 'Anti-caking agent', _m, 'Contains aluminium.'),
  'e570': AdditiveInfo('E570', 'Fatty acids (stearic acid)', 'Anti-caking agent', _n, 'From vegetable or animal fat.'),
  'e575': AdditiveInfo('E575', 'Glucono delta-lactone', 'Acidity regulator', _n, 'Mild acid from glucose.'),
  // ---- Flavour enhancers ----
  'e620': AdditiveInfo('E620', 'Glutamic acid', 'Flavour enhancer', _l, 'Savoury taste; can lead to eating more.'),
  'e621': AdditiveInfo('E621', 'Monosodium glutamate (MSG)', 'Flavour enhancer', _l, 'Savoury taste; some people report headaches; adds sodium.'),
  'e627': AdditiveInfo('E627', 'Disodium guanylate', 'Flavour enhancer', _l, 'Boosts savoury taste; avoid with gout.'),
  'e631': AdditiveInfo('E631', 'Disodium inosinate', 'Flavour enhancer', _l, 'Boosts savoury taste; often from meat or fish.'),
  'e635': AdditiveInfo('E635', 'Disodium ribonucleotides', 'Flavour enhancer', _l, 'Boosts savoury taste; avoid with gout.'),
  // ---- Glazing agents, others ----
  'e901': AdditiveInfo('E901', 'Beeswax', 'Glazing agent', _n, 'Shiny coating; not vegan.'),
  'e903': AdditiveInfo('E903', 'Carnauba wax', 'Glazing agent', _n, 'Shiny coating from palm leaves.'),
  'e904': AdditiveInfo('E904', 'Shellac', 'Glazing agent', _n, 'Shiny coating from insects; not vegan.'),
  'e920': AdditiveInfo('E920', 'L-cysteine', 'Flour treatment', _l, 'Softens dough; can come from feathers or hair.'),
  'e941': AdditiveInfo('E941', 'Nitrogen', 'Packaging gas', _n, 'Keeps packaged food fresh.'),
  // ---- Sweeteners ----
  'e950': AdditiveInfo('E950', 'Acesulfame K', 'Sweetener', _m, 'Artificial sweetener; questions over long-term effects.'),
  'e951': AdditiveInfo('E951', 'Aspartame', 'Sweetener', _m, 'Artificial sweetener; WHO "possibly carcinogenic"; not for PKU.'),
  'e952': AdditiveInfo('E952', 'Cyclamates', 'Sweetener', _m, 'Artificial sweetener; banned in the US.'),
  'e954': AdditiveInfo('E954', 'Saccharin', 'Sweetener', _m, 'Artificial sweetener; may affect gut bacteria.'),
  'e955': AdditiveInfo('E955', 'Sucralose', 'Sweetener', _m, 'Artificial sweetener; may affect gut bacteria and blood sugar response.'),
  'e960': AdditiveInfo('E960', 'Steviol glycosides (stevia)', 'Sweetener', _n, 'Sweetener from the stevia plant.'),
  'e965': AdditiveInfo('E965', 'Maltitol', 'Sweetener', _l, 'Sugar alcohol; large amounts cause bloating or diarrhoea.'),
  'e967': AdditiveInfo('E967', 'Xylitol', 'Sweetener', _l, 'Sugar alcohol; good for teeth; toxic to dogs.'),
  'e968': AdditiveInfo('E968', 'Erythritol', 'Sweetener', _l, 'Sugar alcohol; a 2023 study linked high blood levels to heart risk.'),
  // ---- Modified starches ----
  'e1400': AdditiveInfo('E1400', 'Dextrin', 'Thickener', _n, 'Starch broken down by heat.'),
  'e1404': AdditiveInfo('E1404', 'Oxidised starch', 'Thickener', _n, 'Modified starch.'),
  'e1412': AdditiveInfo('E1412', 'Distarch phosphate', 'Thickener', _n, 'Modified starch.'),
  'e1414': AdditiveInfo('E1414', 'Acetylated distarch phosphate', 'Thickener', _n, 'Modified starch.'),
  'e1420': AdditiveInfo('E1420', 'Acetylated starch', 'Thickener', _n, 'Modified starch.'),
  'e1422': AdditiveInfo('E1422', 'Acetylated distarch adipate', 'Thickener', _n, 'Modified starch.'),
  'e1442': AdditiveInfo('E1442', 'Hydroxypropyl distarch phosphate', 'Thickener', _n, 'Modified starch.'),
  'e1450': AdditiveInfo('E1450', 'Starch sodium octenyl succinate', 'Thickener / emulsifier', _n, 'Modified starch.'),
  'e1520': AdditiveInfo('E1520', 'Propylene glycol', 'Humectant', _l, 'Keeps food moist; fine in small amounts.'),
};

/// The table key for an Open Food Facts tag ("en:e336i" -> "e336").
/// Sub-types (i, ii, iii...) of the same additive share one entry, so
/// "E336" and "E336i" show once.
String? _keyFor(String tag) {
  final k = tag.split(':').last.toLowerCase().replaceAll(RegExp(r'[^a-z0-9]'), '');
  if (_table.containsKey(k)) return k;
  final noRoman = k.replaceAll(RegExp(r'(i{1,3}|iv|vi{0,3}|ix|x)$'), '');
  if (_table.containsKey(noRoman)) return noRoman;
  final noLetters = k.replaceAll(RegExp(r'[a-z]+$'), '');
  if (_table.containsKey(noLetters)) return noLetters;
  return null;
}

/// Turns Open Food Facts tags ("en:e250", "en:e322i") into additive info,
/// most concerning first, each additive once. [userLevels] ("e332" -> level)
/// are the user's own choices and win over the app's levels.
List<AdditiveInfo> lookupAdditives(List<String> tags, {Map<String, Risk> userLevels = const {}}) {
  final out = <AdditiveInfo>[];
  final seen = <String>{};
  for (final t in tags) {
    final key = _keyFor(t);
    final AdditiveInfo info;
    if (key != null) {
      info = _table[key]!;
    } else {
      // Not in our table: show the code, rated low concern by default.
      final raw = t.split(':').last.toLowerCase();
      final base = raw.replaceAll(RegExp(r'(i{1,3}|iv|vi{0,3})$'), '');
      final code = 'E${base.replaceFirst(RegExp(r'^e'), '')}';
      info = AdditiveInfo(code, 'Other additive', '', Risk.limited,
          'Not in our list yet. Search "$code" to learn more.', known: false);
    }
    final mine = userLevels[info.key];
    if (seen.add(info.key)) out.add(mine == null ? info : info.withRisk(mine));
  }
  out.sort((a, b) => b.risk.index.compareTo(a.risk.index));
  return out;
}

/// Additive names in plain words ("sodium benzoate") -> table key ("e211"),
/// for finding additives in ingredient text read from a photo.
Map<String, String> additiveCodesByName() => {
      for (final e in _table.entries)
        e.value.name.replaceAll(RegExp(r'\s*\(.*?\)'), '').trim().toLowerCase(): e.key,
    };

/// The additive an ingredient word names, by E-number ("e330", "E 330") or by
/// name ("citric acid"). Null if it is not an additive in the table.
AdditiveInfo? additiveForIngredient(String word) {
  final w = word.toLowerCase().trim();
  final code = _keyFor(w.replaceAll(' ', ''));
  if (code != null) return _table[code];
  for (final a in _table.values) {
    final name = a.name.toLowerCase();
    final plain = name.replaceAll(RegExp(r'\s*\(.*\)'), '');
    if (name == w || plain == w) return a;
  }
  return null;
}
