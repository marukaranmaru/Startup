import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../theme.dart';

/// A very faint, scattered pattern behind every page (Dec 2026): food icons mixed with
/// ingredient words (salt, sugar, whey, soy...), for a subtle "ingredients" feel.
/// Drawn from Material icons and text, so there are no image files to ship or license.
/// Painted once for the whole app by [AppBackground]; pages keep a transparent background.
class FoodPattern extends StatelessWidget {
  const FoodPattern({super.key});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return IgnorePointer(
      child: RepaintBoundary(
        child: CustomPaint(
          painter: _FoodPatternPainter(
              dark ? Colors.white.withValues(alpha: 0.045) : brandGreen.withValues(alpha: 0.085)),
        ),
      ),
    );
  }
}

/// The app's page background: the theme's background colour with the faint
/// [FoodPattern] on top, behind every route (used in MaterialApp.builder).
class AppBackground extends StatelessWidget {
  final Widget child;
  const AppBackground({super.key, required this.child});

  @override
  Widget build(BuildContext context) {
    final dark = Theme.of(context).brightness == Brightness.dark;
    return ColoredBox(
      color: dark ? AppTheme.darkBg : AppTheme.lightBg,
      child: Stack(children: [const Positioned.fill(child: FoodPattern()), child]),
    );
  }
}

class _FoodPatternPainter extends CustomPainter {
  final Color color;
  _FoodPatternPainter(this.color);

  static const _icons = [
    Icons.eco_outlined,
    Icons.egg_outlined,
    Icons.bakery_dining_outlined,
    Icons.local_cafe_outlined,
    Icons.rice_bowl_outlined,
    Icons.icecream_outlined,
    Icons.set_meal_outlined,
    Icons.local_pizza_outlined,
    Icons.cake_outlined,
    Icons.spa_outlined,
  ];
  static const _words = [
    'salt', 'sugar', 'whey', 'soy', 'gluten', 'palm oil', 'milk', 'wheat', 'honey', 'gelatin',
    'cocoa', 'oats', 'sesame', 'peanut', 'egg', 'yeast', 'vinegar', 'garlic', 'onion', 'rice',
  ];

  TextPainter _tp(String text, TextStyle style) =>
      TextPainter(text: TextSpan(text: text, style: style), textDirection: TextDirection.ltr)..layout();

  @override
  void paint(Canvas canvas, Size size) {
    const cellW = 96.0, cellH = 70.0;
    final rnd = math.Random(11); // fixed seed: the same pattern every time
    var n = 0;
    for (var y = -cellH / 2; y < size.height + cellH; y += cellH) {
      final row = (y / cellH).round();
      for (var x = (row.isOdd ? cellW / 2 : 0.0) - cellW / 2; x < size.width + cellW; x += cellW) {
        // alternate an icon and an ingredient word
        final TextPainter tp;
        if (n.isEven) {
          final icon = _icons[(n ~/ 2) % _icons.length];
          tp = _tp(String.fromCharCode(icon.codePoint),
              TextStyle(fontFamily: icon.fontFamily, package: icon.fontPackage, fontSize: 24, color: color));
        } else {
          tp = _tp(_words[(n ~/ 2) % _words.length],
              TextStyle(fontSize: 13, fontStyle: FontStyle.italic, fontWeight: FontWeight.w600, color: color));
        }
        n++;
        canvas.save();
        canvas.translate(x + rnd.nextDouble() * 14 - 7, y + rnd.nextDouble() * 14 - 7);
        canvas.rotate((rnd.nextDouble() - 0.5) * 0.5);
        tp.paint(canvas, Offset(-tp.width / 2, -tp.height / 2));
        canvas.restore();
      }
    }
  }

  @override
  bool shouldRepaint(_FoodPatternPainter old) => old.color != color;
}
