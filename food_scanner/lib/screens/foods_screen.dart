import 'dart:async';

import 'package:flutter/material.dart';

import '../config.dart';
import '../services/app_state.dart';
import '../services/catalog.dart';
import '../services/scoring.dart';
import '../widgets/score_badge.dart';
import 'result_screen.dart';
import '../theme.dart';
import '../services/bug_report.dart';

/// Food Explorer: every food in our database (scanned by users or imported from
/// Open Food Facts), with its score, category and quick facts. Search, browse by
/// category, sort, and load more as you scroll. "+" adds a food to your history.
class FoodsScreen extends StatefulWidget {
  final String? initialGroup;
  const FoodsScreen({super.key, this.initialGroup});

  @override
  State<FoodsScreen> createState() => _FoodsScreenState();
}

class _FoodsScreenState extends State<FoodsScreen> {
  final _scroll = ScrollController();
  final _search = TextEditingController();
  Timer? _debounce;

  final List<CatalogItem> _items = [];
  List<(String, int)> _groups = [];
  String _query = '';
  String? _group;
  CatalogSort _sort = CatalogSort.popular;
  bool _loading = false; // a page request is in flight
  bool _hasMore = true;
  String? _error;
  int _request = 0; // ignores answers to outdated requests

  @override
  void initState() {
    super.initState();
    _group = widget.initialGroup;
    _scroll.addListener(() {
      if (_scroll.position.pixels > _scroll.position.maxScrollExtent - 600) _loadMore();
    });
    _reload();
    _loadGroups();
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _scroll.dispose();
    _search.dispose();
    super.dispose();
  }

  Future<void> _loadGroups() async {
    try {
      final g = await CatalogApi.groupCounts();
      if (mounted) setState(() => _groups = g);
    } catch (_) {}
  }

  Future<void> _reload() async {
    _items.clear();
    _hasMore = true;
    _error = null;
    _loading = false;
    await _loadMore(force: true);
  }

  Future<void> _loadMore({bool force = false}) async {
    if ((_loading && !force) || !_hasMore) return;
    final req = ++_request;
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final page = await CatalogApi.page(
          query: _query, group: _group, sort: _sort, offset: _items.length);
      if (!mounted || req != _request) return;
      setState(() {
        _items.addAll(page);
        _hasMore = page.length == CatalogApi.pageSize;
        _loading = false;
      });
    } catch (e) {
      if (!mounted || req != _request) return;
      setState(() {
        _error = 'Could not load foods. Check your internet connection.';
        _loading = false;
      });
    }
  }

  void _onSearch(String v) {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 400), () {
      if (v.trim() == _query) return;
      _query = v.trim();
      _reload();
    });
  }

  void _setGroup(String? g) {
    if (g == _group) return;
    setState(() => _group = g);
    _reload();
  }

  Future<void> _openCategories() async {
    final picked = await Navigator.of(context).push<String>(MaterialPageRoute(
        builder: (_) => _CategoriesScreen(groups: _groups, selected: _group)));
    if (picked != null) _setGroup(picked == 'All' ? null : picked);
  }

  @override
  Widget build(BuildContext context) {
    final total = _groups.fold<int>(0, (a, g) => a + g.$2);
    return Scaffold(
      appBar: AppBar(
        title: const Text('Food Explorer', style: TextStyle(fontWeight: FontWeight.w800)),
        actions: [
          const ReportBugButton(screen: 'Food Explorer'),
          IconButton(
            tooltip: 'Categories',
            icon: const Icon(Icons.category_outlined),
            onPressed: _openCategories,
          ),
          PopupMenuButton<CatalogSort>(
            tooltip: 'Sort',
            icon: const Icon(Icons.sort_rounded),
            initialValue: _sort,
            onSelected: (v) {
              setState(() => _sort = v);
              _reload();
            },
            itemBuilder: (_) => const [
              PopupMenuItem(value: CatalogSort.popular, child: Text('Most scanned')),
              PopupMenuItem(value: CatalogSort.healthiest, child: Text('Healthiest first')),
              PopupMenuItem(value: CatalogSort.leastHealthy, child: Text('Least healthy first')),
              PopupMenuItem(value: CatalogSort.recent, child: Text('Recently added')),
            ],
          ),
          const SizedBox(width: 4),
        ],
      ),
      body: RefreshIndicator(
        onRefresh: () async {
          _loadGroups();
          await _reload();
        },
        child: ListView(
          controller: _scroll,
          physics: const AlwaysScrollableScrollPhysics(),
          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
          children: [
            TextField(
              controller: _search,
              textInputAction: TextInputAction.search,
              decoration: InputDecoration(
                hintText: 'Search food, brand, category or barcode',
                prefixIcon: const Icon(Icons.search_rounded),
                isDense: true,
                suffixIcon: _search.text.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close_rounded),
                        onPressed: () {
                          _search.clear();
                          _onSearch('');
                          setState(() {});
                        },
                      ),
              ),
              onChanged: (v) {
                setState(() {});
                _onSearch(v);
              },
              onSubmitted: (v) {
                _debounce?.cancel();
                _query = v.trim();
                _reload();
              },
            ),
            const SizedBox(height: 10),
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  _chip('All', total, _group == null, () => _setGroup(null)),
                  for (final (g, n) in _groups) _chip(g, n, _group == g, () => _setGroup(g)),
                ],
              ),
            ),
            const SizedBox(height: 6),
            ..._listBody(),
          ],
        ),
      ),
    );
  }

  Widget _chip(String label, int count, bool selected, VoidCallback onTap) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(
          label: Text(count > 0 ? '$label · $count' : label),
          selected: selected,
          onSelected: (_) => onTap(),
        ),
      );

  List<Widget> _listBody() {
    if (!AppConfig.hasSupabase && !AppConfig.demo) {
      return const [
        _Empty(
            icon: Icons.storage_rounded,
            text: 'Food Explorer needs the online database, which is not set up in this build.')
      ];
    }
    if (_items.isEmpty && _loading) {
      return const [
        Padding(
          padding: EdgeInsets.symmetric(vertical: 48),
          child: Center(child: CircularProgressIndicator()),
        )
      ];
    }
    if (_items.isEmpty && _error != null) {
      return [_Empty(icon: Icons.cloud_off_rounded, text: _error!, action: _reload)];
    }
    if (_items.isEmpty) {
      return [
        _Empty(
          icon: _query.isEmpty ? Icons.qr_code_scanner_rounded : Icons.search_off_rounded,
          text: _query.isEmpty && _group == null
              ? 'No foods yet. Scanned and imported foods show up here with their ratings.'
              : 'Nothing matches. Try another word or category.',
        )
      ];
    }
    return [
      for (final i in _items) _FoodTile(item: i),
      if (_loading)
        const Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Center(child: CircularProgressIndicator()),
        )
      else if (_error != null)
        Center(child: TextButton(onPressed: _loadMore, child: const Text('Couldn\'t load more. Try again')))
      else if (!_hasMore)
        Padding(
          padding: EdgeInsets.symmetric(vertical: 16),
          child: Center(child: Text('That\'s everything', style: TextStyle(color: context.faint))),
        ),
    ];
  }
}

class _FoodTile extends StatelessWidget {
  final CatalogItem item;
  const _FoodTile({required this.item});

  Future<void> _add(BuildContext context) async {
    await AppState.I.addToHistory(
      barcode: item.barcode,
      name: item.name,
      brand: item.brand,
      imageUrl: item.imageUrl,
      score: item.score,
    );
    if (!context.mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
        content: Text('${item.name} added to your history'),
        duration: const Duration(seconds: 2),
      ));
  }

  @override
  Widget build(BuildContext context) {
    final i = item;
    final tags = <(String, Color)>[
      if (i.nutriScore != null) ('Nutri-Score ${i.nutriScore!.toUpperCase()}', _nutriColor(i.nutriScore!)),
      if (i.nova != null) ('NOVA ${i.nova}', i.nova! >= 4 ? const Color(0xFFE0453A) : context.muted),
      if (i.diet != null)
        (i.diet!, i.diet == 'Non-vegetarian' ? context.amberText : const Color(0xFF1E9E4A)),
      if (i.hasPalmOil) ('Palm oil', context.amberText),
      if (i.scanCount > 0) ('Scanned ${i.scanCount}×', context.faint),
    ];
    return Container(
      margin: const EdgeInsets.symmetric(vertical: 4),
      decoration: BoxDecoration(color: context.card, borderRadius: BorderRadius.circular(16)),
      child: InkWell(
        borderRadius: BorderRadius.circular(16),
        onTap: () => Navigator.of(context).push(
            MaterialPageRoute(builder: (_) => ResultScreen(barcode: i.barcode, browse: true))),
        child: Padding(
          padding: const EdgeInsets.fromLTRB(12, 12, 4, 12),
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
                    style: TextStyle(color: context.muted, fontSize: 13)),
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
            const SizedBox(width: 6),
            Column(children: [
              ScoreChip(score: i.score),
              const SizedBox(height: 2),
              Text(HealthScore.labelFor(i.score),
                  style: TextStyle(fontSize: 11.5, color: HealthScore.colorFor(i.score))),
              ListenableBuilder(
                listenable: AppState.I,
                builder: (context, _) {
                  final added = AppState.I.inHistory(i.barcode);
                  return IconButton(
                    visualDensity: VisualDensity.compact,
                    tooltip: added ? 'In your history' : 'Add to my history',
                    icon: Icon(added ? Icons.check_circle_rounded : Icons.add_circle_outline_rounded,
                        color: const Color(0xFF1E9E4A)),
                    onPressed: added ? null : () => _add(context),
                  );
                },
              ),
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

/// Grid of food groups with how many foods each has. Returns the picked group.
class _CategoriesScreen extends StatelessWidget {
  final List<(String, int)> groups;
  final String? selected;
  const _CategoriesScreen({required this.groups, required this.selected});

  static const _icons = <String, IconData>{
    'Drinks': Icons.local_drink_outlined,
    'Dairy': Icons.icecream_outlined,
    'Cereals & breakfast': Icons.breakfast_dining_outlined,
    'Bread & bakery': Icons.bakery_dining_outlined,
    'Sweets': Icons.cake_outlined,
    'Snacks': Icons.cookie_outlined,
    'Meat & fish': Icons.set_meal_outlined,
    'Fruit & veg': Icons.eco_outlined,
    'Sauces & spreads': Icons.soup_kitchen_outlined,
    'Meals': Icons.dinner_dining_outlined,
    'Other': Icons.more_horiz_rounded,
  };

  @override
  Widget build(BuildContext context) {
    final counts = {for (final (g, n) in groups) g: n};
    final names = [
      'All',
      ...foodGroups.where(counts.containsKey),
      ...counts.keys.where((g) => !foodGroups.contains(g)),
    ];
    final total = counts.values.fold<int>(0, (a, b) => a + b);
    return Scaffold(
      appBar: AppBar(title: const Text('Categories', style: TextStyle(fontWeight: FontWeight.w800))),
      body: GridView.count(
        crossAxisCount: 2,
        padding: const EdgeInsets.all(16),
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 1.6,
        children: [
          for (final g in names)
            Material(
              color: (g == 'All' ? selected == null : selected == g)
                  ? context.greenTint
                  : context.card,
              borderRadius: BorderRadius.circular(16),
              child: InkWell(
                borderRadius: BorderRadius.circular(16),
                onTap: () => Navigator.of(context).pop(g),
                child: Padding(
                  padding: const EdgeInsets.all(14),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Icon(g == 'All' ? Icons.apps_rounded : _icons[g] ?? Icons.label_outline,
                        color: const Color(0xFF1E9E4A)),
                    const Spacer(),
                    Text(g, style: const TextStyle(fontWeight: FontWeight.w700)),
                    Text('${g == 'All' ? total : counts[g] ?? 0} foods',
                        style: TextStyle(color: context.muted, fontSize: 12.5)),
                  ]),
                ),
              ),
            ),
        ],
      ),
    );
  }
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
          Icon(icon, size: 48, color: context.faintest),
          const SizedBox(height: 10),
          Text(text, textAlign: TextAlign.center, style: TextStyle(color: context.muted)),
          if (action != null) ...[
            const SizedBox(height: 8),
            TextButton(onPressed: action, child: const Text('Try again')),
          ],
        ]),
      );
}
