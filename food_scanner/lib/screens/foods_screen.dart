import 'package:flutter/material.dart';

import '../config.dart';
import '../services/catalog.dart';
import '../services/scoring.dart';
import '../widgets/score_badge.dart';
import 'result_screen.dart';

enum _Sort { popular, healthiest, leastHealthy, recent }

/// "Food ratings": every product anyone has scanned, with its score, category
/// and quick facts. Search, filter by food group, and sort.
class FoodsScreen extends StatefulWidget {
  const FoodsScreen({super.key});

  @override
  State<FoodsScreen> createState() => _FoodsScreenState();
}

class _FoodsScreenState extends State<FoodsScreen> {
  List<CatalogItem> _all = [];
  bool _loading = true;
  String? _error;
  String _query = '';
  String _group = 'All';
  _Sort _sort = _Sort.popular;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final items = await CatalogApi.load();
      if (!mounted) return;
      setState(() {
        _all = items;
        _loading = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not load food ratings. Check your internet connection.';
        _loading = false;
      });
    }
  }

  List<CatalogItem> get _visible {
    final q = _query.trim().toLowerCase();
    final list = _all.where((i) {
      if (_group != 'All' && i.group != _group) return false;
      if (q.isEmpty) return true;
      return i.name.toLowerCase().contains(q) ||
          i.brand.toLowerCase().contains(q) ||
          i.categoryLabel.toLowerCase().contains(q) ||
          i.barcode.contains(q);
    }).toList();
    switch (_sort) {
      case _Sort.popular:
        list.sort((a, b) => b.scanCount.compareTo(a.scanCount));
      case _Sort.healthiest:
        list.sort((a, b) => b.score.compareTo(a.score));
      case _Sort.leastHealthy:
        list.sort((a, b) => a.score.compareTo(b.score));
      case _Sort.recent:
        list.sort((a, b) => (b.lastScanned ?? DateTime(2000)).compareTo(a.lastScanned ?? DateTime(2000)));
    }
    return list;
  }

  @override
  Widget build(BuildContext context) {
    final groups = <String>{for (final i in _all) i.group}.toList()..sort();
    final items = _visible;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Food ratings', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          PopupMenuButton<_Sort>(
            tooltip: 'Sort',
            icon: const Icon(Icons.sort_rounded),
            initialValue: _sort,
            onSelected: (v) => setState(() => _sort = v),
            itemBuilder: (_) => const [
              PopupMenuItem(value: _Sort.popular, child: Text('Most scanned')),
              PopupMenuItem(value: _Sort.healthiest, child: Text('Healthiest first')),
              PopupMenuItem(value: _Sort.leastHealthy, child: Text('Least healthy first')),
              PopupMenuItem(value: _Sort.recent, child: Text('Recently scanned')),
            ],
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            TextField(
              decoration: const InputDecoration(
                hintText: 'Search food, brand or category',
                prefixIcon: Icon(Icons.search_rounded),
                isDense: true,
              ),
              onChanged: (v) => setState(() => _query = v),
            ),
            const SizedBox(height: 10),
            if (groups.length > 1)
              SizedBox(
                height: 40,
                child: ListView(
                  scrollDirection: Axis.horizontal,
                  children: [
                    for (final g in ['All', ...groups])
                      Padding(
                        padding: const EdgeInsets.only(right: 8),
                        child: ChoiceChip(
                          label: Text(g),
                          selected: _group == g,
                          onSelected: (_) => setState(() => _group = g),
                        ),
                      ),
                  ],
                ),
              ),
            const SizedBox(height: 6),
            if (_loading)
              const Padding(
                padding: EdgeInsets.symmetric(vertical: 48),
                child: Center(child: CircularProgressIndicator()),
              )
            else if (_error != null)
              _Empty(icon: Icons.cloud_off_rounded, text: _error!, action: _load)
            else if (!AppConfig.hasSupabase && !AppConfig.demo)
              const _Empty(
                  icon: Icons.storage_rounded,
                  text: 'Food ratings need the online database, which is not set up in this build.')
            else if (_all.isEmpty)
              const _Empty(
                  icon: Icons.qr_code_scanner_rounded,
                  text: 'No foods yet. Every product anyone scans shows up here with its rating.')
            else if (items.isEmpty)
              const _Empty(icon: Icons.search_off_rounded, text: 'Nothing matches your search.')
            else ...[
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Text('${items.length} ${items.length == 1 ? 'food' : 'foods'}',
                    style: const TextStyle(color: Colors.black54)),
              ),
              for (final i in items) _FoodTile(item: i),
            ],
          ],
        ),
      ),
    );
  }
}

class _FoodTile extends StatelessWidget {
  final CatalogItem item;
  const _FoodTile({required this.item});

  @override
  Widget build(BuildContext context) {
    final i = item;
    final tags = <(String, Color)>[
      if (i.nutriScore != null) ('Nutri-Score ${i.nutriScore!.toUpperCase()}', _nutriColor(i.nutriScore!)),
      if (i.nova != null) ('NOVA ${i.nova}', i.nova! >= 4 ? const Color(0xFFE0453A) : Colors.black54),
      if (i.diet != null)
        (i.diet!, i.diet == 'Non-vegetarian' ? const Color(0xFFB7791F) : const Color(0xFF1E9E4A)),
      if (i.hasPalmOil) ('Palm oil', const Color(0xFFB7791F)),
      ('Scanned ${i.scanCount}×', Colors.black45),
    ];
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(color: Colors.white, borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.of(context)
            .push(MaterialPageRoute(builder: (_) => ResultScreen(barcode: i.barcode))),
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            ProductThumb(url: i.imageUrl, size: 52),
            const SizedBox(width: 12),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text(i.name,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(fontWeight: FontWeight.w700)),
                const SizedBox(height: 2),
                Text([if (i.brand.isNotEmpty) i.brand, i.categoryLabel].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: Colors.black54, fontSize: 13)),
                const SizedBox(height: 6),
                Wrap(spacing: 6, runSpacing: 4, children: [
                  for (final (label, color) in tags)
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: color.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(label, style: TextStyle(fontSize: 11.5, color: color)),
                    ),
                ]),
              ]),
            ),
            const SizedBox(width: 8),
            Column(children: [
              ScoreChip(score: i.score),
              const SizedBox(height: 4),
              Text(HealthScore.labelFor(i.score),
                  style: TextStyle(fontSize: 11.5, color: HealthScore.colorFor(i.score))),
            ]),
          ]),
        ),
      ),
    );
  }

  static Color _nutriColor(String g) => switch (g) {
        'a' => const Color(0xFF038141),
        'b' => const Color(0xFF85BB2F),
        'c' => const Color(0xFFB59400),
        'd' => const Color(0xFFEE8100),
        _ => const Color(0xFFE63E11),
      };
}

class _Empty extends StatelessWidget {
  final IconData icon;
  final String text;
  final VoidCallback? action;
  const _Empty({required this.icon, required this.text, this.action});

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.symmetric(vertical: 40, horizontal: 16),
        child: Column(children: [
          Icon(icon, size: 48, color: Colors.black26),
          const SizedBox(height: 10),
          Text(text, textAlign: TextAlign.center, style: const TextStyle(color: Colors.black54)),
          if (action != null) ...[
            const SizedBox(height: 8),
            TextButton(onPressed: action, child: const Text('Try again')),
          ],
        ]),
      );
}
