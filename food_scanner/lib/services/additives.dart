/// A small, editable table of common additives and a rough level of concern.
/// This is a starting point, not medical advice: adjust it to your own sources.
enum Risk { none, limited, moderate, high }

class AdditiveInfo {
  final String code; // "E250"
  final String name;
  final Risk risk;
  const AdditiveInfo(this.code, this.name, this.risk);
}

const _table = <String, AdditiveInfo>{
  'e102': AdditiveInfo('E102', 'Tartrazine (colour)', Risk.moderate),
  'e104': AdditiveInfo('E104', 'Quinoline yellow (colour)', Risk.moderate),
  'e110': AdditiveInfo('E110', 'Sunset yellow (colour)', Risk.moderate),
  'e122': AdditiveInfo('E122', 'Azorubine (colour)', Risk.moderate),
  'e124': AdditiveInfo('E124', 'Ponceau 4R (colour)', Risk.moderate),
  'e129': AdditiveInfo('E129', 'Allura red (colour)', Risk.moderate),
  'e150c': AdditiveInfo('E150c', 'Ammonia caramel', Risk.moderate),
  'e150d': AdditiveInfo('E150d', 'Sulphite ammonia caramel', Risk.moderate),
  'e171': AdditiveInfo('E171', 'Titanium dioxide', Risk.high),
  'e202': AdditiveInfo('E202', 'Potassium sorbate', Risk.limited),
  'e211': AdditiveInfo('E211', 'Sodium benzoate', Risk.moderate),
  'e220': AdditiveInfo('E220', 'Sulphur dioxide', Risk.moderate),
  'e249': AdditiveInfo('E249', 'Potassium nitrite', Risk.high),
  'e250': AdditiveInfo('E250', 'Sodium nitrite', Risk.high),
  'e251': AdditiveInfo('E251', 'Sodium nitrate', Risk.high),
  'e252': AdditiveInfo('E252', 'Potassium nitrate', Risk.high),
  'e282': AdditiveInfo('E282', 'Calcium propionate', Risk.limited),
  'e300': AdditiveInfo('E300', 'Ascorbic acid (vitamin C)', Risk.none),
  'e306': AdditiveInfo('E306', 'Tocopherols (vitamin E)', Risk.none),
  'e320': AdditiveInfo('E320', 'BHA', Risk.high),
  'e321': AdditiveInfo('E321', 'BHT', Risk.moderate),
  'e322': AdditiveInfo('E322', 'Lecithins', Risk.none),
  'e322i': AdditiveInfo('E322', 'Lecithin', Risk.none),
  'e330': AdditiveInfo('E330', 'Citric acid', Risk.none),
  'e338': AdditiveInfo('E338', 'Phosphoric acid', Risk.moderate),
  'e407': AdditiveInfo('E407', 'Carrageenan', Risk.moderate),
  'e412': AdditiveInfo('E412', 'Guar gum', Risk.none),
  'e415': AdditiveInfo('E415', 'Xanthan gum', Risk.none),
  'e433': AdditiveInfo('E433', 'Polysorbate 80', Risk.moderate),
  'e440': AdditiveInfo('E440', 'Pectin', Risk.none),
  'e466': AdditiveInfo('E466', 'Carboxymethylcellulose', Risk.moderate),
  'e471': AdditiveInfo('E471', 'Mono- and diglycerides of fatty acids', Risk.limited),
  'e500': AdditiveInfo('E500', 'Sodium carbonates', Risk.none),
  'e621': AdditiveInfo('E621', 'Monosodium glutamate', Risk.limited),
  'e950': AdditiveInfo('E950', 'Acesulfame K', Risk.moderate),
  'e951': AdditiveInfo('E951', 'Aspartame', Risk.moderate),
  'e952': AdditiveInfo('E952', 'Cyclamates', Risk.moderate),
  'e954': AdditiveInfo('E954', 'Saccharin', Risk.moderate),
  'e955': AdditiveInfo('E955', 'Sucralose', Risk.moderate),
};

/// Turns Open Food Facts tags ("en:e250", "en:e322i") into additive info.
List<AdditiveInfo> lookupAdditives(List<String> tags) {
  final out = <AdditiveInfo>[];
  final seen = <String>{};
  for (final t in tags) {
    final key = t.split(':').last.toLowerCase();
    final info = _table[key] ??
        _table[key.replaceAll(RegExp(r'[a-z]+$'), '')] ??
        AdditiveInfo(key.toUpperCase(), 'Additive', Risk.limited);
    if (seen.add(info.code)) out.add(info);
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
