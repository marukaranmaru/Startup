import 'package:flutter/material.dart';

import '../models/product.dart';
import 'additives.dart';

/// Health score 0-100, built like this:
///   60% nutrition (Nutri-Score style points per 100 g/ml)
///   30% additives (fewer and safer is better)
///   10% organic label
/// Any high-concern additive caps the final score at 49.
class HealthScore {
  final int score;
  final int nutrition;
  final int additivesScore;
  final bool organic;
  final List<AdditiveInfo> additives;
  final List<NutrientLine> nutrients;
  final List<String> suggestions;
  final List<String> positives;
  final List<String> warnings; // clashes with the user's diet preferences
  final bool hasNutritionData;

  const HealthScore({
    required this.score,
    required this.nutrition,
    required this.additivesScore,
    required this.organic,
    required this.additives,
    required this.nutrients,
    required this.suggestions,
    required this.positives,
    required this.warnings,
    required this.hasNutritionData,
  });

  String get label => labelFor(score);
  Color get color => colorFor(score);

  static String labelFor(int s) =>
      s >= 75 ? 'Excellent' : s >= 50 ? 'Good' : s >= 25 ? 'Poor' : 'Bad';

  static Color colorFor(int s) => s >= 75
      ? const Color(0xFF1E9E4A)
      : s >= 50
          ? const Color(0xFF7CC242)
          : s >= 25
              ? const Color(0xFFF29A2E)
              : const Color(0xFFE0453A);
}

enum Level { low, moderate, high }

class NutrientLine {
  final String name;
  final double value;
  final String unit;
  final Level level;
  final bool goodWhenHigh; // fibre, protein
  /// Amount in one serving (as on the package label), when known. [value] is per 100 g/ml.
  final double? perServing;
  const NutrientLine(this.name, this.value, this.unit, this.level,
      {this.goodWhenHigh = false, this.perServing});

  /// Is this line good news for the user?
  bool get isGood => goodWhenHigh ? level != Level.low : level == Level.low;
}

int _points(double? v, List<double> thresholds) {
  if (v == null) return 0;
  var p = 0;
  for (final t in thresholds) {
    if (v > t) p++;
  }
  return p;
}

double _interp(double x, List<List<double>> pts) {
  if (x <= pts.first[0]) return pts.first[1];
  for (var i = 1; i < pts.length; i++) {
    if (x <= pts[i][0]) {
      final x0 = pts[i - 1][0], y0 = pts[i - 1][1], x1 = pts[i][0], y1 = pts[i][1];
      return y0 + (y1 - y0) * (x - x0) / (x1 - x0);
    }
  }
  return pts.last[1];
}

Level _level(double v, double moderate, double high) =>
    v > high ? Level.high : v > moderate ? Level.moderate : Level.low;

String _fmt(double v) => v >= 10 ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

HealthScore scoreProduct(Product p, {Set<String> prefs = const {}, Map<String, Risk> additiveLevels = const {}}) {
  final energy = p.per100('energy-kj') ?? ((p.per100('energy-kcal') ?? 0) * 4.184);
  final sugars = p.per100('sugars');
  final fat = p.per100('fat');
  final satFat = p.per100('saturated-fat');
  final salt = p.per100('salt') ?? ((p.per100('sodium') ?? 0) * 2.5);
  final fiber = p.per100('fiber');
  final protein = p.per100('proteins');
  final fruitVeg = p.per100('fruits-vegetables-nuts-estimate-from-ingredients') ??
      p.per100('fruits-vegetables-nuts');
  final drink = p.isBeverage;
  final hasData = sugars != null || fat != null || satFat != null || p.per100('energy-kj') != null;

  // ---- Nutrition (Nutri-Score style) ----
  int neg;
  if (drink) {
    neg = _points(energy, [0, 30, 60, 90, 120, 150, 180, 210, 240, 270]) +
        _points(sugars, [0, 1.5, 3, 4.5, 6, 7.5, 9, 10.5, 12, 13.5]);
  } else {
    neg = _points(energy, [335, 670, 1005, 1340, 1675, 2010, 2345, 2680, 3015, 3350]) +
        _points(sugars, [4.5, 9, 13.5, 18, 22.5, 27, 31, 36, 40, 45]);
  }
  neg += _points(satFat, [1, 2, 3, 4, 5, 6, 7, 8, 9, 10]);
  neg += _points(salt * 400, [90, 180, 270, 360, 450, 540, 630, 720, 810, 900]);
  final fvPts = fruitVeg == null ? 0 : (fruitVeg > 80 ? 5 : fruitVeg > 60 ? 2 : fruitVeg > 40 ? 1 : 0);
  final fiberPts = _points(fiber, [0.9, 1.9, 2.8, 3.7, 4.7]);
  final proteinPts = _points(protein, [1.6, 3.2, 4.8, 6.4, 8.0]);
  final pos = fvPts + fiberPts + ((neg >= 11 && fvPts < 5) ? 0 : proteinPts);
  final n = (neg - pos).toDouble();

  var nutrition = _interp(n, [
    [-10, 100], [-1, 80], [0, 78], [2, 70], [3, 68], [10, 45], [11, 43], [18, 20], [19, 18], [30, 0],
  ]).round();
  if (p.isWater) nutrition = 100;
  if (!hasData && !p.isWater) nutrition = 50; // unknown: stay neutral

  // ---- Additives ----
  final adds = lookupAdditives(p.additives, userLevels: additiveLevels);
  final high = adds.where((a) => a.risk == Risk.high).length;
  final moderate = adds.where((a) => a.risk == Risk.moderate).length;
  final limited = adds.where((a) => a.risk == Risk.limited).length;
  final additivesScore = (100 - 35 * high - 15 * moderate - 5 * limited).clamp(0, 100);

  // ---- Total ----
  var total = (0.6 * nutrition + 0.3 * additivesScore + (p.isOrganic ? 10 : 0)).round();
  if (high > 0 && total > 49) total = 49;
  total = total.clamp(0, 100);

  // ---- Nutrient lines (UK traffic-light thresholds per 100 g; halved for drinks) ----
  final k = drink ? 0.5 : 1.0;
  final lines = <NutrientLine>[];
  double? srv(String key) => p.perServing(key);
  final saltServing = srv('salt') ?? (srv('sodium') != null ? srv('sodium')! * 2.5 : null);
  if (sugars != null) {
    lines.add(NutrientLine('Sugar', sugars, 'g', _level(sugars, 5 * k, 22.5 * k),
        perServing: srv('sugars')));
  }
  if (fat != null) {
    lines.add(NutrientLine('Fat', fat, 'g', _level(fat, 3 * k, 17.5 * k), perServing: srv('fat')));
  }
  if (satFat != null) {
    lines.add(NutrientLine('Saturated fat', satFat, 'g', _level(satFat, 1.5 * k, 5 * k),
        perServing: srv('saturated-fat')));
  }
  if (p.per100('salt') != null || p.per100('sodium') != null) {
    lines.add(NutrientLine('Salt', salt, 'g', _level(salt, 0.3 * k, 1.5 * k),
        perServing: saltServing));
  }
  if (fiber != null) {
    lines.add(NutrientLine('Fibre', fiber, 'g', _level(fiber, 2.9, 5.9),
        goodWhenHigh: true, perServing: srv('fiber')));
  }
  if (protein != null) {
    lines.add(NutrientLine('Protein', protein, 'g', _level(protein, 4.9, 7.9),
        goodWhenHigh: true, perServing: srv('proteins')));
  }
  if (energy > 0) {
    final kcal = p.per100('energy-kcal') ?? energy / 4.184;
    final kcalServing = srv('energy-kcal') ?? (srv('energy-kj') != null ? srv('energy-kj')! / 4.184 : null);
    lines.add(NutrientLine('Calories', kcal, 'kcal',
        _level(kcal, drink ? 20 : 160, drink ? 45 : 400), perServing: kcalServing));
  }

  // Show the worst first: red (high in something to limit), then orange, then green.
  int rank(NutrientLine l) => l.isGood ? 2 : (l.level == Level.high ? 0 : 1);
  final order = {for (var i = 0; i < lines.length; i++) lines[i]: i};
  lines.sort((a, b) {
    final r = rank(a).compareTo(rank(b));
    return r != 0 ? r : order[a]!.compareTo(order[b]!); // keep the usual order within a colour
  });

  // ---- Suggestions ----
  final tips = <String>[];
  final good = <String>[];
  for (final l in lines) {
    final unit = l.unit == 'kcal' ? ' kcal' : ' ${l.unit}';
    final amt = l.perServing != null
        ? '${_fmt(l.perServing!)}$unit per serving, ${_fmt(l.value)}$unit per 100 ${drink ? 'ml' : 'g'}'
        : '${_fmt(l.value)}$unit per 100 ${drink ? 'ml' : 'g'}';
    if (!l.goodWhenHigh && l.level == Level.high) {
      switch (l.name) {
        case 'Sugar':
          tips.add('High in sugar ($amt). Look for an unsweetened or reduced-sugar version, or keep portions small.');
        case 'Salt':
          tips.add('High in salt ($amt). A low-sodium option would be better for blood pressure.');
        case 'Saturated fat':
          tips.add('High in saturated fat ($amt). Choose versions made with unsaturated oils.');
        case 'Fat':
          tips.add('High in fat ($amt). Have it occasionally rather than every day.');
        case 'Calories':
          tips.add('Very energy-dense ($amt). Mind the portion size.');
      }
    }
    if (l.goodWhenHigh && l.level == Level.high) {
      good.add('Good source of ${l.name.toLowerCase()} ($amt).');
    }
    if (!l.goodWhenHigh && l.level == Level.low && l.name != 'Calories') {
      good.add('Low in ${l.name.toLowerCase()}.');
    }
  }
  if (high > 0) {
    tips.add('Contains ${high == 1 ? 'an additive' : '$high additives'} of high concern '
        '(${adds.where((a) => a.risk == Risk.high).map((a) => a.code).join(', ')}). '
        'Try a product without ${high == 1 ? 'it' : 'them'}.');
  } else if (moderate > 0) {
    tips.add('Contains $moderate additive${moderate == 1 ? '' : 's'} of moderate concern. '
        'Simpler ingredient lists are usually a better pick.');
  }
  if (adds.isEmpty && p.additives.isEmpty) good.add('No additives.');
  if (p.isOrganic) good.add('Organic.');
  if (!hasData) tips.add('Nutrition facts are missing for this product, so the score is only an estimate.');

  // ---- Diet preference warnings ----
  final warn = <String>[];
  bool hasA(String t) => p.allergens.contains(t);
  if (prefs.contains('vegan') && p.analysis.contains('en:non-vegan')) warn.add('Not vegan');
  if (prefs.contains('vegetarian') && p.analysis.contains('en:non-vegetarian')) warn.add('Not vegetarian');
  if (prefs.contains('palm_oil_free') && p.analysis.contains('en:palm-oil')) warn.add('Contains palm oil');
  if (prefs.contains('no_gluten') && hasA('en:gluten')) warn.add('Contains gluten');
  if (prefs.contains('no_milk') && hasA('en:milk')) warn.add('Contains milk');
  if (prefs.contains('no_eggs') && hasA('en:eggs')) warn.add('Contains eggs');
  if (prefs.contains('no_nuts') && hasA('en:nuts')) warn.add('Contains tree nuts');
  if (prefs.contains('no_peanuts') && hasA('en:peanuts')) warn.add('Contains peanuts');
  if (prefs.contains('no_soy') && hasA('en:soybeans')) warn.add('Contains soy');

  return HealthScore(
    score: total,
    nutrition: nutrition,
    additivesScore: additivesScore,
    organic: p.isOrganic,
    additives: adds,
    nutrients: lines,
    suggestions: tips,
    positives: good,
    warnings: warn,
    hasNutritionData: hasData,
  );
}
