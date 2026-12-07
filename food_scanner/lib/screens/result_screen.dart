import 'package:flutter/material.dart';

import '../models/product.dart';
import '../services/additives.dart';
import '../services/app_state.dart';
import '../services/off_api.dart';
import '../services/scoring.dart';
import '../widgets/score_badge.dart';

class ResultScreen extends StatefulWidget {
  final String barcode;
  const ResultScreen({super.key, required this.barcode});

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  Product? _product;
  HealthScore? _score;
  List<(Product, int)> _alts = [];
  bool _loading = true;
  bool _notFound = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _notFound = false;
    });
    try {
      final p = await OffApi.fetch(widget.barcode);
      if (!mounted) return;
      if (p == null) {
        setState(() {
          _notFound = true;
          _loading = false;
        });
        return;
      }
      final sc = scoreProduct(p, prefs: AppState.I.prefs);
      setState(() {
        _product = p;
        _score = sc;
        _loading = false;
      });
      AppState.I.addScan(ScanEntry(
        barcode: p.code.isEmpty ? widget.barcode : p.code,
        productName: p.name,
        brand: p.brand,
        imageUrl: p.imageUrl,
        score: sc.score,
        scannedAt: DateTime.now(),
      ));
      final alts = await OffApi.alternatives(p, sc.score).catchError((_) => <(Product, int)>[]);
      if (mounted) setState(() => _alts = alts);
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = 'Could not load this product. Check your internet connection.\n($e)';
          _loading = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Result')),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _notFound
              ? _message(Icons.search_off_rounded, 'Product not found',
                  'Barcode ${widget.barcode} is not in the Open Food Facts database yet.')
              : _error != null
                  ? _message(Icons.wifi_off_rounded, 'Something went wrong', _error!, retry: true)
                  : _body(context),
    );
  }

  Widget _message(IconData icon, String title, String text, {bool retry = false}) => Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 56, color: Colors.black38),
            const SizedBox(height: 12),
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
            if (retry) ...[
              const SizedBox(height: 16),
              FilledButton(onPressed: _load, child: const Text('Try again')),
            ],
          ]),
        ),
      );

  Widget _body(BuildContext context) {
    final p = _product!;
    final s = _score!;
    final t = Theme.of(context).textTheme;
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      children: [
        // Header
        _Card(
          child: Row(children: [
            ProductThumb(url: p.imageUrl, size: 76),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(p.name, style: t.titleMedium!.copyWith(fontWeight: FontWeight.w800)),
                if (p.brand.isNotEmpty)
                  Text([p.brand, if (p.quantity != null) p.quantity].join(' · '),
                      style: t.bodyMedium!.copyWith(color: Colors.black54)),
                const SizedBox(height: 8),
                Text(s.label,
                    style: t.titleLarge!.copyWith(color: s.color, fontWeight: FontWeight.w800)),
              ]),
            ),
            ScoreRing(score: s.score, size: 84),
          ]),
        ),
        if (s.warnings.isNotEmpty)
          Padding(
            padding: const EdgeInsets.only(top: 10),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final w in s.warnings)
                Chip(
                  avatar: const Icon(Icons.warning_amber_rounded, color: Color(0xFFB3261E), size: 18),
                  label: Text(w),
                  backgroundColor: const Color(0xFFFDECEA),
                  side: BorderSide.none,
                ),
            ]),
          ),
        // Score breakdown
        _Section(title: 'Score breakdown', children: [
          _Bar(label: 'Nutrition (60%)', value: s.nutrition),
          _Bar(label: 'Additives (30%)', value: s.additivesScore),
          _Bar(label: 'Organic (10%)', value: s.organic ? 100 : 0),
        ]),
        if (s.suggestions.isNotEmpty || s.positives.isNotEmpty)
          _Section(title: 'Suggestions', children: [
            for (final x in s.suggestions)
              _Bullet(icon: Icons.tips_and_updates_outlined, color: const Color(0xFFE07B00), text: x),
            for (final x in s.positives)
              _Bullet(icon: Icons.check_circle_outline_rounded, color: const Color(0xFF1E9E4A), text: x),
          ]),
        if (s.nutrients.isNotEmpty)
          _Section(title: p.isBeverage ? 'Nutrition per 100 ml' : 'Nutrition per 100 g', children: [
            for (final n in s.nutrients) _NutrientRow(n),
          ]),
        _Section(title: 'Additives (${s.additives.length})', children: [
          if (s.additives.isEmpty)
            const _Bullet(icon: Icons.check_circle_outline_rounded, color: Color(0xFF1E9E4A), text: 'No additives listed.')
          else
            for (final a in s.additives) _AdditiveRow(a),
        ]),
        _Section(title: 'Ingredients', children: [
          if (p.ingredientList.isEmpty)
            const Text('No ingredient list available.', style: TextStyle(color: Colors.black54))
          else
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final i in p.ingredientList)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                  decoration: BoxDecoration(
                    color: const Color(0xFFF1F3EE),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(i, style: const TextStyle(fontSize: 13)),
                ),
            ]),
        ]),
        if (_alts.isNotEmpty)
          _Section(title: 'Healthier choices', children: [
            for (final (a, sc) in _alts)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: ProductThumb(url: a.imageUrl, size: 48),
                title: Text(a.name, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text(a.brand),
                trailing: ScoreChip(score: sc),
                onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => ResultScreen(barcode: a.code))),
              ),
          ]),
        const SizedBox(height: 16),
        Text('Barcode ${p.code} · Data from Open Food Facts (openfoodfacts.org), ODbL licence.',
            textAlign: TextAlign.center, style: t.bodySmall!.copyWith(color: Colors.black45)),
      ],
    );
  }
}

class _Card extends StatelessWidget {
  final Widget child;
  const _Card({required this.child});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.circular(20),
          boxShadow: const [BoxShadow(color: Color(0x0F000000), blurRadius: 12, offset: Offset(0, 4))],
        ),
        child: child,
      );
}

class _Section extends StatelessWidget {
  final String title;
  final List<Widget> children;
  const _Section({required this.title, required this.children});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: _Card(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title,
                style: Theme.of(context).textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w800)),
            const SizedBox(height: 10),
            ...children,
          ]),
        ),
      );
}

class _Bullet extends StatelessWidget {
  final IconData icon;
  final Color color;
  final String text;
  const _Bullet({required this.icon, required this.color, required this.text});
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 5),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(icon, color: color, size: 20),
          const SizedBox(width: 10),
          Expanded(child: Text(text, style: const TextStyle(height: 1.35))),
        ]),
      );
}

class _Bar extends StatelessWidget {
  final String label;
  final int value;
  const _Bar({required this.label, required this.value});
  @override
  Widget build(BuildContext context) {
    final c = HealthScore.colorFor(value);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 5),
      child: Row(children: [
        SizedBox(width: 120, child: Text(label, style: const TextStyle(fontSize: 13))),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: value / 100,
              minHeight: 10,
              backgroundColor: c.withValues(alpha: 0.15),
              valueColor: AlwaysStoppedAnimation(c),
            ),
          ),
        ),
        SizedBox(width: 36, child: Text('$value', textAlign: TextAlign.right)),
      ]),
    );
  }
}

class _NutrientRow extends StatelessWidget {
  final NutrientLine n;
  const _NutrientRow(this.n);
  @override
  Widget build(BuildContext context) {
    final color = n.isGood
        ? const Color(0xFF1E9E4A)
        : n.level == Level.high
            ? const Color(0xFFE0453A)
            : const Color(0xFFF29A2E);
    final word = switch (n.level) { Level.low => 'Low', Level.moderate => 'Moderate', Level.high => 'High' };
    final v = n.value >= 10 ? n.value.toStringAsFixed(0) : n.value.toStringAsFixed(1);
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 10),
        Expanded(child: Text(n.name)),
        Text('$v ${n.unit}', style: const TextStyle(fontWeight: FontWeight.w600)),
        const SizedBox(width: 10),
        SizedBox(
          width: 72,
          child: Text(word, textAlign: TextAlign.right, style: TextStyle(color: color, fontSize: 13)),
        ),
      ]),
    );
  }
}

class _AdditiveRow extends StatelessWidget {
  final AdditiveInfo a;
  const _AdditiveRow(this.a);
  @override
  Widget build(BuildContext context) {
    final (color, word) = switch (a.risk) {
      Risk.none => (const Color(0xFF1E9E4A), 'No concern'),
      Risk.limited => (const Color(0xFF7CC242), 'Limited'),
      Risk.moderate => (const Color(0xFFF29A2E), 'Moderate'),
      Risk.high => (const Color(0xFFE0453A), 'High'),
    };
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 10),
        SizedBox(width: 54, child: Text(a.code, style: const TextStyle(fontWeight: FontWeight.w700))),
        Expanded(child: Text(a.name)),
        Text(word, style: TextStyle(color: color, fontSize: 13)),
      ]),
    );
  }
}
