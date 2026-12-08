import 'dart:io';

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/material.dart';

import '../services/scoring.dart';
import '../theme.dart';

/// Round score ring: "72 / 100" with a coloured arc.
class ScoreRing extends StatelessWidget {
  final int score;
  final double size;
  const ScoreRing({super.key, required this.score, this.size = 96});

  @override
  Widget build(BuildContext context) {
    final color = HealthScore.colorFor(score);
    return SizedBox(
      width: size,
      height: size,
      child: Stack(
        fit: StackFit.expand,
        children: [
          CircularProgressIndicator(
            value: score / 100,
            strokeWidth: size * 0.09,
            backgroundColor: color.withValues(alpha: 0.15),
            valueColor: AlwaysStoppedAnimation(color),
            strokeCap: StrokeCap.round,
          ),
          Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text('$score',
                    style: TextStyle(
                        fontSize: size * 0.32, fontWeight: FontWeight.w800, color: color, height: 1)),
                Text('/100',
                    style: TextStyle(fontSize: size * 0.13, color: context.muted, height: 1.2)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Small coloured dot + label, used in lists.
class ScoreChip extends StatelessWidget {
  final int score;
  const ScoreChip({super.key, required this.score});

  @override
  Widget build(BuildContext context) {
    final color = HealthScore.colorFor(score);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.12),
        borderRadius: BorderRadius.circular(20),
      ),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        Container(width: 9, height: 9, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 6),
        Text('$score  ${HealthScore.labelFor(score)}',
            style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 13)),
      ]),
    );
  }
}

/// Product photo, or a placeholder when there is none.
class ProductThumb extends StatelessWidget {
  final String? url;
  final double size;
  const ProductThumb({super.key, this.url, this.size = 56});

  @override
  Widget build(BuildContext context) {
    final placeholder = Container(
      width: size,
      height: size,
      decoration: BoxDecoration(
        color: context.placeholder,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Icon(Icons.local_grocery_store_outlined, color: const Color(0xFF5A8A4A), size: size * 0.5),
    );
    if (url == null || url!.isEmpty) return placeholder;
    // A photo taken on the phone (No barcode > product photo) is a local file path.
    final local = !kIsWeb && !url!.startsWith('http');
    return ClipRRect(
      borderRadius: BorderRadius.circular(12),
      child: local
          ? Image.file(File(url!.replaceFirst('file://', '')),
              width: size, height: size, fit: BoxFit.cover, errorBuilder: (_, __, ___) => placeholder)
          : Image.network(url!,
          width: size,
          height: size,
          fit: BoxFit.cover,
          errorBuilder: (_, __, ___) => placeholder),
    );
  }
}
