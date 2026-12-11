import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:qr_flutter/qr_flutter.dart';
import 'package:share_plus/share_plus.dart';
import 'package:url_launcher/url_launcher.dart';

import '../services/additives.dart';
import '../services/app_state.dart';
import '../services/catalog.dart';
import '../services/ingredient_filters.dart';
import '../services/ingredient_info.dart';
import '../services/list_templates.dart';
import '../services/shared_lists.dart';
import '../widgets/mic_button.dart';
import 'scanner_screen.dart';
import '../theme.dart';
import '../services/bug_report.dart';
import 'new_ingredients_screen.dart';

/// "My ingredient lists": the user's own lists (Non-veg, Egg, Dairy, Vegetarian,
/// Vegan, Unlisted and any they add). Each ingredient on a product goes into every
/// list that names it; anything not named goes to Unlisted.
class FiltersScreen extends StatefulWidget {
  const FiltersScreen({super.key});

  @override
  State<FiltersScreen> createState() => _FiltersScreenState();
}

class _FiltersScreenState extends State<FiltersScreen> {
  final _search = TextEditingController();
  String _query = '';

  @override
  void dispose() {
    _search.dispose();
    super.dispose();
  }

  void _setQuery(String q) => setState(() => _query = q);

  Future<void> _add(BuildContext context) async {
    final name = await _askText(context, title: 'New List', label: 'List name', hint: 'e.g. Onion & garlic');
    if (name == null || name.trim().isEmpty) return;
    final list = AppState.I.filters;
    final f = IngredientFilters.newList(list, name);
    // New lists go just above Unlisted.
    await AppState.I.saveFilters(IngredientFilters.withList(list, f));
    if (context.mounted) {
      Navigator.of(context).push(MaterialPageRoute(builder: (_) => FilterEditScreen(id: f.id)));
    }
  }

  Widget _searchBox() => Padding(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
        child: TextField(
          controller: _search,
          textInputAction: TextInputAction.search,
          onChanged: _setQuery,
          decoration: InputDecoration(
            hintText: 'Search an ingredient, e.g. egg',
            prefixIcon: const Icon(Icons.search_rounded),
            suffixIcon: Row(mainAxisSize: MainAxisSize.min, children: [
              if (_query.isNotEmpty)
                IconButton(
                  tooltip: 'Clear',
                  icon: const Icon(Icons.close_rounded),
                  onPressed: () {
                    _search.clear();
                    _setQuery('');
                  },
                ),
              // Keyed: the Clear button appears in front of it once words are heard; without the
              // key the mic was rebuilt there and stopped listening after the first word.
              MicButton(key: const ValueKey('mic'), controller: _search, onChanged: _setQuery),
            ]),
          ),
        ),
      );

  /// Every list that has the searched ingredient, with the matching words highlighted.
  Widget _results(List<IngredientFilter> list) {
    final found = IngredientFilters.search(list, _query);
    final q = IngredientFilters.clean(_query);
    if (found.isEmpty) {
      return ListView(padding: const EdgeInsets.all(24), children: [
        Text('"$q" is not in any of your lists.', style: TextStyle(color: context.muted)),
        const SizedBox(height: 4),
        Text('Ingredients no list names show under Unlisted.', style: TextStyle(color: context.faint)),
      ]);
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            'Found in ${found.length} ${found.length == 1 ? 'list' : 'lists'}. Tap a word to open its list.',
            style: TextStyle(color: context.muted),
          ),
        ),
        for (final (f, words) in found)
          Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            decoration: BoxDecoration(
              color: context.card,
              borderRadius: BorderRadius.circular(14),
              border: Border(left: BorderSide(color: Color(f.color), width: 5)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              InkWell(
                onTap: () => Navigator.of(context)
                    .push(MaterialPageRoute(builder: (_) => FilterEditScreen(id: f.id, highlight: words.first))),
                child: Row(children: [
                  Expanded(
                    child: Text(f.name,
                        style: TextStyle(fontWeight: FontWeight.w700, color: Color(f.color), fontSize: 15)),
                  ),
                  Icon(Icons.chevron_right_rounded, color: context.fainter),
                ]),
              ),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final w in words)
                  ActionChip(
                    label: Text(w, style: const TextStyle(fontWeight: FontWeight.w700)),
                    backgroundColor: context.highlight,
                    side: BorderSide(color: Color(f.color), width: 1.5),
                    onPressed: () => Navigator.of(context)
                        .push(MaterialPageRoute(builder: (_) => FilterEditScreen(id: f.id, highlight: w))),
                  ),
              ]),
            ]),
          ),
      ],
    );
  }

  Future<void> _reorder(int oldIndex, int newIndex) async {
    final l = [...AppState.I.filters];
    if (newIndex > oldIndex) newIndex--;
    final x = l.removeAt(oldIndex);
    l.insert(newIndex, x);
    await AppState.I.saveFilters(l);
  }

  /// The original of a template list (matched by name), or null.
  static IngredientFilter? _templateOriginal(IngredientFilter f) {
    for (final t in ListTemplates.all) {
      if (t.name.toLowerCase() == f.name.trim().toLowerCase()) {
        return IngredientFilter(id: f.id, name: t.name, color: t.color, terms: t.terms, alertLevel: AlertLevel.alert);
      }
    }
    return null;
  }

  /// Reset lists: one checkbox per app list (Non-veg, Egg, Dairy, Vegetarian,
  /// Vegan) and per template list the user has. An app list the user still has
  /// goes back to how it came; one that's missing (deleted, or renamed, which
  /// makes it the user's own list) is added back as a new list. Template lists go
  /// back to their template. Nothing else is touched.
  Future<void> _resetAll(BuildContext context) async {
    final lists = AppState.I.filters;
    // Unlisted only holds words removed from other lists, so it has no reset.
    final defaults = IngredientFilters.defaults();
    // (key, label, subtitle, colour)
    final options = <(String, String, String, int)>[
      for (final d in defaults.where((d) => !d.catchAll))
        lists.any((f) => f.id == d.id)
            ? ('app:${d.id}', d.name, 'Came with the app: reset it', d.color)
            : ('app:${d.id}', d.name, 'Not in your lists: add it back', d.color),
      for (final f in lists)
        if (!f.builtIn && _templateOriginal(f) != null) ('tpl:${f.id}', f.name, 'From a template: reset it', f.color),
    ];
    final others = lists.where((f) => !f.builtIn && _templateOriginal(f) == null).map((f) => f.name).toList();
    final picked = <String>{};
    final ok = await showDialog<bool>(
      context: context,
      builder: (context) => StatefulBuilder(
        builder: (context, setLocal) => AlertDialog(
          title: const Text('Reset Lists'),
          content: SizedBox(
            width: double.maxFinite,
            child: ListView(shrinkWrap: true, children: [
              const Text('Tick the lists to put back to how they came. Your changes to them are lost.'),
              const SizedBox(height: 8),
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('All', style: TextStyle(fontWeight: FontWeight.w700)),
                tristate: true,
                value: picked.length == options.length
                    ? true
                    : picked.isEmpty
                        ? false
                        : null,
                onChanged: (_) => setLocal(() {
                  if (picked.length == options.length) {
                    picked.clear();
                  } else {
                    picked.addAll(options.map((o) => o.$1));
                  }
                }),
              ),
              for (final o in options)
                CheckboxListTile(
                  contentPadding: EdgeInsets.zero,
                  secondary: CircleAvatar(radius: 8, backgroundColor: Color(o.$4)),
                  title: Text(o.$2),
                  subtitle: Text(o.$3),
                  value: picked.contains(o.$1),
                  onChanged: (v) => setLocal(() => v == true ? picked.add(o.$1) : picked.remove(o.$1)),
                ),
              if (others.isNotEmpty) ...[
                const SizedBox(height: 8),
                Text('Your own lists stay as they are: ${others.join(', ')}.',
                    style: TextStyle(color: context.muted, fontSize: 13)),
              ],
            ]),
          ),
          actions: [
            TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
            FilledButton(
              onPressed: picked.isEmpty ? null : () => Navigator.of(context).pop(true),
              child: Text(picked.isEmpty ? 'Reset' : 'Reset ${picked.length}'),
            ),
          ],
        ),
      ),
    );
    if (ok != true || picked.isEmpty) return;
    var out = [
      for (final f in AppState.I.filters)
        if (f.builtIn && picked.contains('app:${f.id}'))
          defaults.firstWhere((d) => d.id == f.id)
        else if (picked.contains('tpl:${f.id}'))
          _templateOriginal(f) ?? f
        else
          f,
    ];
    for (final d in defaults) {
      if (picked.contains('app:${d.id}') && !out.any((f) => f.id == d.id)) {
        out = IngredientFilters.withList(out, d);
      }
    }
    await AppState.I.saveFilters(out);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
        content: Text('${picked.length} list${picked.length == 1 ? '' : 's'} reset.'),
      ));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.I,
      builder: (context, _) {
        final list = AppState.I.filters;
        return Scaffold(
          appBar: AppBar(
            // Title shrinks on very narrow phones instead of being cut off. Report a Bug
            // is the bug icon on the right, as on other pages; Import, Reset and New list
            // are in the bar at the bottom.
            title: const FittedBox(
              fit: BoxFit.scaleDown,
              alignment: Alignment.centerLeft,
              child: Text('Manage Ingredient Rules'),
            ),
            actions: const [ReportBugButton(screen: 'Manage Ingredient Rules'), SizedBox(width: 4)],
          ),
          // Bottom action bar (Dec 2026, replaces a floating pill of small icons):
          // full width, card colour with a hairline on top; Import and Reset as equal
          // outlined buttons, New list as the main (filled) button.
          bottomNavigationBar: Container(
            decoration: BoxDecoration(
              color: context.card,
              border: Border(top: BorderSide(color: context.line)),
            ),
            child: SafeArea(
              top: false,
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 10, 16, 10),
                child: Row(children: [
                  Expanded(
                    flex: 4,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12), minimumSize: const Size(0, 46)),
                      onPressed: () => showImportListDialog(context),
                      icon: const Icon(Icons.download_rounded, size: 20),
                      label: const Text('Import'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 4,
                    child: OutlinedButton.icon(
                      style: OutlinedButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12), minimumSize: const Size(0, 46)),
                      onPressed: () => _resetAll(context),
                      icon: const Icon(Icons.restart_alt_rounded, size: 20),
                      label: const Text('Reset'),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    flex: 5,
                    child: FilledButton.icon(
                      style: FilledButton.styleFrom(
                          padding: const EdgeInsets.symmetric(vertical: 12), minimumSize: const Size(0, 46)),
                      onPressed: () => _add(context),
                      icon: const Icon(Icons.add_rounded, size: 20),
                      label: const Text('New list'),
                    ),
                  ),
                ]),
              ),
            ),
          ),
          body: Column(children: [
            _searchBox(),
            Expanded(
              child: _query.trim().isNotEmpty
                  ? _results(list)
                  : ReorderableListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                      buildDefaultDragHandles: false,
                      onReorder: _reorder,
                      header: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                        Material(
                          color: context.greenTint,
                          borderRadius: BorderRadius.circular(14),
                          child: ListTile(
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                            leading: const Icon(Icons.library_add_outlined, color: Color(0xFF1E9E4A)),
                            title: const Text('Add Ready-Made Lists', style: TextStyle(fontWeight: FontWeight.w700)),
                            subtitle: const Text('Allergies (milk, eggs, peanuts...), halal, Jain, gluten and more'),
                            trailing: const Icon(Icons.chevron_right_rounded),
                            onTap: () => Navigator.of(context)
                                .push(MaterialPageRoute(builder: (_) => const ListTemplatesScreen())),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Padding(
                          padding: EdgeInsets.only(bottom: 12),
                          child: Text(
                            'Products show their ingredients sorted into these lists, in this order. '
                            'Tap a list to edit it; drag to reorder.',
                            style: TextStyle(color: context.muted),
                          ),
                        ),
                      ]),
                      itemCount: list.length,
                      itemBuilder: (context, i) {
                        final f = list[i];
                        return Container(
                          key: ValueKey(f.id),
                          margin: const EdgeInsets.symmetric(vertical: 4),
                          decoration: BoxDecoration(
                            color: context.card,
                            borderRadius: BorderRadius.circular(14),
                            border: Border(left: BorderSide(color: Color(f.color), width: 5)),
                          ),
                          child: ListTile(
                            leading: CircleAvatar(
                              radius: 14,
                              backgroundColor: Color(f.color).withValues(alpha: 0.15),
                              child: Text('${i + 1}',
                                  style: TextStyle(color: Color(f.color), fontWeight: FontWeight.w800, fontSize: 13)),
                            ),
                            title: Text(f.name, style: TextStyle(fontWeight: FontWeight.w700, color: Color(f.color))),
                            subtitle: Text(
                              f.catchAll
                                  ? 'System list · everything not in another list'
                                  : '${f.terms.length} ${f.terms.length == 1 ? 'word' : 'words'}'
                                      '${f.terms.isEmpty ? '' : ': ${f.terms.take(4).join(', ')}${f.terms.length > 4 ? '…' : ''}'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                            ),
                            trailing: Row(mainAxisSize: MainAxisSize.min, children: [
                              // Share this list (code + QR). Was one Share button for all lists
                              // at the bottom, which asked which list to share.
                              if (!f.catchAll)
                                IconButton(
                                  tooltip: 'Share ${f.name}',
                                  visualDensity: VisualDensity.compact,
                                  icon: Icon(Icons.share_rounded, color: context.faint),
                                  onPressed: () => f.terms.isEmpty
                                      ? ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
                                          content: Text('Add some ingredients to this list before sharing it.')))
                                      : shareIngredientList(context, f),
                                ),
                              if (!f.catchAll)
                                IconButton(
                                  tooltip: 'Delete list',
                                  visualDensity: VisualDensity.compact,
                                  icon: Icon(Icons.delete_outline_rounded, color: context.faint),
                                  onPressed: () => deleteIngredientList(context, f),
                                ),
                              ReorderableDragStartListener(
                                index: i,
                                child: const Padding(
                                  padding: EdgeInsets.all(8),
                                  child: Icon(Icons.drag_handle_rounded),
                                ),
                              ),
                            ]),
                            // New/Unlisted is a locked system list: its page shows what's waiting for review.
                            onTap: () => Navigator.of(context).push(MaterialPageRoute(
                                builder: (_) => f.catchAll ? NewIngredientsScreen(list: f) : FilterEditScreen(id: f.id))),
                          ),
                        );
                      },
                      footer: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        const SizedBox(height: 20),
                        const Text('My Additive Levels', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                        const SizedBox(height: 4),
                        Text(
                          AppState.I.additiveLevels.isEmpty
                              ? "Additives use the app's concern levels: No, Limited, Moderate or High concern. "
                                  'Tap an additive on any product to see what it is.'
                              : "Your own levels win over the app's. Tap the x to go back to the app's level.",
                          style: TextStyle(color: context.muted),
                        ),
                        const SizedBox(height: 8),
                        Wrap(spacing: 6, runSpacing: 6, children: [
                          for (final e in AppState.I.additiveLevels.entries)
                            InputChip(
                              label: Text('${e.key.toUpperCase()}: ${e.value.label}'),
                              onDeleted: () => AppState.I.setAdditiveLevel(e.key, null),
                            ),
                        ]),
                        const SizedBox(height: 8),
                        TextButton.icon(
                          icon: const Icon(Icons.restore_rounded),
                          label: const Text('Reset all lists to the defaults'),
                          onPressed: () async {
                            final ok = await _confirm(context, 'Reset all lists?',
                                'Your own lists and every change you made will be removed.');
                            if (ok) await AppState.I.saveFilters(IngredientFilters.defaults());
                          },
                        ),
                      ]),
                    ),
            ),
          ]),
        );
      },
    );
  }
}

/// Edit one list: its name, colour and words.
class FilterEditScreen extends StatefulWidget {
  final String id;

  /// A word to highlight and scroll to (from the search on My ingredient lists).
  final String? highlight;
  const FilterEditScreen({super.key, required this.id, this.highlight});

  @override
  State<FilterEditScreen> createState() => _FilterEditScreenState();
}

class _FilterEditScreenState extends State<FilterEditScreen> {
  final _word = TextEditingController();
  final _wordFocus = FocusNode();
  final _highlightKey = GlobalKey();

  /// 'move', 'copy' or 'delete' while the user is picking ingredients; null otherwise.
  String? _mode;
  final _selected = <String>{};

  void _startSelect(String mode) => setState(() {
        _mode = mode;
        _selected.clear();
      });

  void _endSelect() => setState(() {
        _mode = null;
        _selected.clear();
      });

  Future<void> _next(IngredientFilter f) async {
    if (_selected.isEmpty) return;
    if (_mode == 'delete') return _deleteSelected(f);
    final move = _mode == 'move';
    final terms = _selected.toList()..sort();
    final done = await moveOrCopyIngredients(context, terms: terms, from: f, move: move);
    if (done) _endSelect();
    // The list was emptied and deleted: leave its page.
    if (_f == null && mounted) Navigator.of(context).pop();
  }

  /// Delete mode: after a confirmation, takes the selected words out of this
  /// list. A word no other list has goes to Unlisted if it is a primary (common)
  /// ingredient; a word the user added themselves is deleted completely (its
  /// private ingredient is removed by the database when it's in no list).
  /// If the list is left empty, offers to delete it.
  Future<void> _deleteSelected(IngredientFilter f) async {
    final terms = _selected.toList()..sort();
    final filters = AppState.I.filters;
    final only = terms.where((t) => IngredientFilters.listsWith(filters, t).every((x) => x.id == f.id)).toList();
    final primary = await CatalogApi.primaryWords(only);
    if (!mounted) return;
    bool isPrimary(String t) => primary == null || primary.contains(t.toLowerCase());
    final toUnlisted = only.where(isPrimary).length;
    final gone = only.length - toUnlisted;
    final n = terms.length;
    final what = n == 1 ? '"${terms.first}"' : '$n ingredients';
    final ok = await _confirm(
        context,
        'Delete $what from ${f.name}?',
        [
          if (n > 1) terms.join(', '),
          if (toUnlisted > 0)
            n == 1
                ? 'It\'s a primary ingredient and isn\'t in any other list, so it will move to Unlisted.'
                : '$toUnlisted ${toUnlisted == 1 ? 'is a primary ingredient' : 'are primary ingredients'} in no other list, '
                    'so ${toUnlisted == 1 ? 'it' : 'they'} will move to Unlisted.',
          if (gone > 0)
            n == 1
                ? 'It\'s an ingredient you added and isn\'t in any other list, so it will be permanently deleted '
                    'and won\'t be in any list.'
                : '$gone ${gone == 1 ? 'is an ingredient' : 'are ingredients'} you added and in no other list, so '
                    '${gone == 1 ? 'it' : 'they'} will be permanently deleted and won\'t be in any list.',
        ].join('\n\n'));
    if (!ok || !mounted) return;
    var out = AppState.I.filters;
    for (final t in terms) {
      out = IngredientFilters.removeTerm(out, f.id, t, toUnlisted: !only.contains(t) || isPrimary(t));
    }
    await AppState.I.saveFilters(out);
    _endSelect();
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(
          content: Text('$what deleted from ${f.name}'
              '${toUnlisted > 0 ? '. $toUnlisted moved to Unlisted' : ''}'
              '${gone > 0 ? '. $gone permanently deleted' : ''}')));
    if (await offerDeleteEmptyList(context, f.id) && mounted) Navigator.of(context).pop();
  }

  /// What's typed in the box: filters the words below as you type.
  String get _typed => IngredientFilters.clean(_word.text);

  @override
  void initState() {
    super.initState();
    _word.addListener(() => setState(() {}));
    if (widget.highlight != null) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        final c = _highlightKey.currentContext;
        if (c != null) {
          Scrollable.ensureVisible(c, alignment: 0.4, duration: const Duration(milliseconds: 300));
        }
      });
    }
  }

  @override
  void dispose() {
    _word.dispose();
    _wordFocus.dispose();
    super.dispose();
  }

  IngredientFilter? get _f {
    for (final f in AppState.I.filters) {
      if (f.id == widget.id) return f;
    }
    return null;
  }

  /// One of the Add / Move / Copy / Delete buttons on a list's page: a tinted
  /// tile with a small icon and a bold label (made smaller Dec 2026). [solid] fills it (Add); [color]
  /// tints it (Delete is red). Disabled ones are greyed out.
  Widget _actionButton(IconData icon, String label, VoidCallback? onPressed, {Color? color, bool solid = false}) {
    final scheme = Theme.of(context).colorScheme;
    final base = color ?? scheme.primary;
    final on = onPressed != null;
    final bg = !on
        ? scheme.onSurface.withValues(alpha: 0.06)
        : solid
            ? base
            : base.withValues(alpha: 0.12);
    final fg = !on
        ? scheme.onSurface.withValues(alpha: 0.35)
        : solid
            ? Colors.white
            : base;
    return Expanded(
      child: Material(
        color: bg,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: onPressed,
          child: Padding(
            padding: const EdgeInsets.symmetric(vertical: 7, horizontal: 4),
            child: Column(mainAxisSize: MainAxisSize.min, children: [
              Icon(icon, color: fg, size: 20),
              const SizedBox(height: 2),
              Text(label,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 12.5)),
            ]),
          ),
        ),
      ),
    );
  }

  /// The Add button: adds what's typed in the search box; with nothing typed it
  /// puts the cursor in the search box (keyboard up) so the word can be typed or
  /// said there, then + or Done adds it. No pop-up.
  Future<void> _addPressed() async {
    if (_word.text.trim().isNotEmpty) return _addWord();
    _wordFocus.requestFocus();
    final ctx = _wordFocus.context;
    if (ctx != null) {
      await Scrollable.ensureVisible(ctx, duration: const Duration(milliseconds: 250), alignment: 0.1);
    }
  }

  /// What's typed, split at commas, semicolons and new lines ("sugar, salt; honey"),
  /// each piece without stray punctuation around it (voice typing adds "honey.").
  static final _edgePunct = RegExp(r"""^[\s.!?:"'()]+|[\s.!?:"'()]+$""");

  static List<String> _typedParts(String text) {
    final out = <String>[];
    for (final x in text.split(RegExp(r'[,;\n]+'))) {
      final c = IngredientFilters.clean(x.replaceAll(_edgePunct, ''));
      if (c.isNotEmpty) out.add(c);
    }
    return out;
  }

  /// Several ingredients typed at once ("a, b, c"): each is added unless the list
  /// already has it (or the same word twice in what was typed); the message names
  /// what was added and what was already there.
  Future<void> _addWords(IngredientFilter f, List<String> parts) async {
    var filters = AppState.I.filters;
    final added = <String>[], already = <String>[];
    for (final part in parts) {
      final t = IngredientFilters.canonical(part);
      final list = filters.firstWhere((x) => x.id == widget.id);
      final have = IngredientFilters.existing(list.terms, t);
      if (have != null) {
        if (!already.contains(have) && !added.contains(have)) already.add(have);
        continue;
      }
      filters = IngredientFilters.copyTerm(filters, t, widget.id);
      added.add(t);
    }
    _word.clear();
    if (added.isNotEmpty) await AppState.I.saveFilters(filters);
    if (!mounted) return;
    final q = (List<String> l) => l.map((x) => '"$x"').join(', ');
    final msg = [
      if (added.isNotEmpty) 'Added ${q(added)} to ${f.name}.',
      if (already.isNotEmpty) '${q(already)} ${already.length == 1 ? 'is' : 'are'} already in ${f.name}.',
    ].join(' ');
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(duration: const Duration(seconds: 5), content: Text(msg)));
  }

  Future<void> _addWord() async {
    final f0 = _f;
    final parts = _typedParts(_word.text);
    if (f0 != null && !f0.catchAll && parts.length > 1) return _addWords(f0, parts);
    // Saved as the cleaned-up singular ("Eggs" -> "egg"), the same form as the
    // ingredient it links to in the database.
    final typed = parts.isEmpty ? '' : parts.first;
    final t = IngredientFilters.canonical(typed);
    if (t.isEmpty) return;
    final f = _f!;
    if (f.catchAll) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(
          content: Text('Unlisted holds ingredients no list names. Add the word to another list instead.')));
      return;
    }
    final already = IngredientFilters.existing(f.terms, t);
    if (already != null) {
      if (typed == already) {
        _word.clear();
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('"$already" is already in ${f.name}')));
        return;
      }
      // A form of it is already there ("egg" when "eggs" is typed): say so, and let
      // the user add the typed word anyway.
      final addAnyway = await showDialog<bool>(
        context: context,
        builder: (d) => AlertDialog(
          title: Text('"$already" is already in ${f.name}'),
          content: Text('"$already" already covers "$typed", so products with "$typed" are '
              'matched by it. Do you still want to add "$typed"?'),
          actions: [
            TextButton(onPressed: () => Navigator.of(d).pop(false), child: const Text("Don't add")),
            FilledButton(onPressed: () => Navigator.of(d).pop(true), child: Text('Add "$typed"')),
          ],
        ),
      );
      if (!mounted) return;
      _word.clear();
      if (addAnyway == true) {
        await AppState.I.saveFilters(IngredientFilters.addExactTerm(AppState.I.filters, typed, widget.id));
        if (mounted) {
          ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('"$typed" added to ${f.name}')));
        }
      }
      return;
    }
    // Typed a plural or other form ("Eggs"): it is added as the cleaned-up word
    // ("egg"), and the message says so (FYI only, no choice to make).
    final cleaned = typed != t;
    final exists = cleaned ? await CatalogApi.ingredientExists(t) : null;
    if (!mounted) return;
    // An ingredient can be in several lists: adding it here keeps it in the others.
    await AppState.I.saveFilters(IngredientFilters.copyTerm(AppState.I.filters, t, widget.id));
    _word.clear();
    if (mounted) {
      final names = IngredientFilters.listsWith(AppState.I.filters, t).map((x) => x.name).toList();
      final note = !cleaned
          ? ''
          : exists == true
              ? '"$typed" was cleaned up to "$t" and linked to the existing ingredient "$t". '
              : exists == false
                  ? '"$typed" was cleaned up to "$t" (a new ingredient). '
                  : '"$typed" was cleaned up to "$t". ';
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          duration: Duration(seconds: cleaned ? 6 : 4),
          content: Text(note +
              (names.length > 1
                  ? '"$t" added to ${f.name}. Now in ${names.length} lists: ${names.join(', ')}'
                  : '"$t" added to ${f.name}'))));
    }
  }

  Future<void> _share(IngredientFilter f) => shareIngredientList(context, f);

  /// Bottom sheet with the colour swatches; tapping one sets it and closes.
  Future<void> _pickColor(IngredientFilter f) => showModalBottomSheet<void>(
        context: context,
        showDragHandle: true,
        builder: (c) => SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text('Colour for ${f.name}', style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w700)),
              const SizedBox(height: 14),
              Wrap(spacing: 12, runSpacing: 12, children: [
                for (final col in IngredientFilters.colors)
                  InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () {
                      _setColor(col);
                      Navigator.of(c).pop();
                    },
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: Color(col),
                        shape: BoxShape.circle,
                        border: Border.all(color: col == f.color ? context.strong : Colors.transparent, width: 3),
                      ),
                      child: col == f.color ? const Icon(Icons.check_rounded, color: Colors.white, size: 22) : null,
                    ),
                  ),
              ]),
            ]),
          ),
        ),
      );

  Future<void> _setColor(int c) => AppState.I.saveFilters([
        for (final x in AppState.I.filters) x.id == widget.id ? x.copyWith(color: c) : x,
      ]);

  Future<void> _setLevel(String level) => AppState.I.saveFilters([
        for (final x in AppState.I.filters) x.id == widget.id ? x.copyWith(alertLevel: level) : x,
      ]);

  Future<void> _rename() async {
    final f = _f!;
    final name = await _askText(context, title: 'Rename List', label: 'List name', initial: f.name);
    if (name == null || name.trim().isEmpty || name.trim() == f.name) return;
    // Renaming one of the app's lists (except Unlisted) makes it the user's own list,
    // with a new id. The app's original can then be brought back with Reset lists
    // as a separate list, without touching this one.
    if (f.builtIn && !f.catchAll) {
      final mine = IngredientFilter(
        id: 'c${DateTime.now().millisecondsSinceEpoch}',
        name: name.trim(),
        color: f.color,
        terms: f.terms,
        alertLevel: f.alertLevel,
      );
      await AppState.I.saveFilters([
        for (final x in AppState.I.filters) x.id == f.id ? mine : x,
      ]);
      if (!mounted) return;
      Navigator.of(context).pushReplacement(MaterialPageRoute(builder: (_) => FilterEditScreen(id: mine.id)));
      return;
    }
    await AppState.I.saveFilters([
      for (final x in AppState.I.filters) x.id == f.id ? x.copyWith(name: name.trim()) : x,
    ]);
  }

  Future<void> _delete() async {
    final nav = Navigator.of(context);
    if (await deleteIngredientList(context, _f!) && mounted) nav.pop();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.I,
      builder: (context, _) {
        final f = _f;
        if (f == null) return const Scaffold(body: SizedBox());
        final allTerms = [...f.terms]..sort();
        final typed = _typed;
        // Filter as you type: only the words containing what's typed.
        final terms = typed.isEmpty ? allTerms : allTerms.where((t) => t.contains(typed)).toList();
        return Scaffold(
          appBar: AppBar(
            title: Text(f.name),
            actions: [
              IconButton(tooltip: 'Share list', icon: const Icon(Icons.share_outlined), onPressed: () => _share(f)),
              if (!f.catchAll)
                IconButton(tooltip: 'Rename', icon: const Icon(Icons.edit_outlined), onPressed: _rename),
              if (f.builtIn && !f.catchAll)
                IconButton(
                  tooltip: 'Reset to default',
                  icon: const Icon(Icons.restore_rounded),
                  onPressed: () async {
                    final ok = await _confirm(context, 'Reset "${f.name}"?',
                        'Its words go back to the defaults (and are taken out of your other lists).');
                    if (ok) {
                      await AppState.I.saveFilters(IngredientFilters.resetList(AppState.I.filters, f.id));
                    }
                  },
                ),
              // Any list can be deleted except Unlisted (it holds what no list names).
              if (!f.catchAll)
                IconButton(tooltip: 'Delete list', icon: const Icon(Icons.delete_outline_rounded), onPressed: _delete),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              Text(
                f.catchAll
                    ? 'Unlisted shows every ingredient that none of your lists names, so nothing is '
                        'counted as vegan (or anything else) unless a list says so. Words removed from '
                        'their only list land here, so every ingredient stays in at least one list. '
                        'To sort one, use Move, or tap it on a product and move it.'
                    : 'Ingredients that contain any of these words go in ${f.name}. '
                        'A word can be in more than one list. Tap a word to learn about it; use Move or Copy to send words to other lists.',
                style: TextStyle(color: context.muted),
              ),
              const SizedBox(height: 14),
              // Colour: one compact row (current colour + Change); the swatches open in a
              // bottom sheet so they don't take up the page.
              InkWell(
                borderRadius: BorderRadius.circular(10),
                onTap: () => _pickColor(f),
                child: Padding(
                  padding: const EdgeInsets.symmetric(vertical: 6),
                  child: Row(children: [
                    const Text('Colour', style: TextStyle(fontWeight: FontWeight.w700)),
                    const SizedBox(width: 12),
                    Container(
                      width: 22,
                      height: 22,
                      decoration: BoxDecoration(color: Color(f.color), shape: BoxShape.circle),
                    ),
                    const Spacer(),
                    Text('Change',
                        style: TextStyle(color: Theme.of(context).colorScheme.primary, fontWeight: FontWeight.w600)),
                    Icon(Icons.chevron_right_rounded, color: context.muted),
                  ]),
                ),
              ),
              const SizedBox(height: 16),
              const Text('When I scan a product with these', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              // Every list has an alert level, Unlisted included (it starts as Silent).
              ...[
                Wrap(spacing: 8, children: [
                  for (final level in AlertLevel.all)
                    ChoiceChip(
                      avatar: Icon(
                        switch (level) {
                          AlertLevel.alert => Icons.notifications_active_outlined,
                          AlertLevel.silent => Icons.notifications_off_outlined,
                          _ => Icons.format_color_fill_rounded,
                        },
                        size: 18,
                      ),
                      label: Text(AlertLevel.label(level)),
                      selected: f.alertLevel == level,
                      onSelected: (_) => _setLevel(level),
                    ),
                ]),
                const SizedBox(height: 6),
                Text(AlertLevel.describe(f.alertLevel), style: TextStyle(color: context.muted, fontSize: 13)),
              ],
              const SizedBox(height: 16),
              TextField(
                controller: _word,
                focusNode: _wordFocus,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _addWord(),
                decoration: InputDecoration(
                  hintText: 'Search or add a word, e.g. honey',
                  prefixIcon: const Icon(Icons.search_rounded),
                  suffixIcon: Row(mainAxisSize: MainAxisSize.min, children: [
                    if (_word.text.isNotEmpty)
                      IconButton(tooltip: 'Clear', icon: const Icon(Icons.close_rounded), onPressed: _word.clear),
                    // Keyed: the Clear button appears in front of it once words are heard; without the
                    // key the mic was rebuilt there and stopped listening after the first word.
                    MicButton(key: const ValueKey('mic'), controller: _word),
                    IconButton(
                        tooltip: 'Add to this list',
                        icon: const Icon(Icons.add_circle_outline_rounded),
                        onPressed: _addWord),
                  ]),
                ),
              ),
              const SizedBox(height: 12),
              // One row of four same-size buttons: Add, Move, Copy, Delete (icon above the
              // label so all four fit on narrow phones). Add does the same as the + in the
              // box; with nothing typed it asks for the ingredient. Move/Copy/Delete are
              // greyed out while the list is empty. Unlisted can't add or delete words
              // (it only holds what no other list names).
              if (_mode == null)
                Row(children: [
                  _actionButton(Icons.add_rounded, 'Add', f.catchAll ? null : _addPressed, solid: true),
                  const SizedBox(width: 8),
                  _actionButton(
                      Icons.drive_file_move_outline, 'Move', terms.isEmpty ? null : () => _startSelect('move')),
                  const SizedBox(width: 8),
                  _actionButton(Icons.copy_rounded, 'Copy', terms.isEmpty ? null : () => _startSelect('copy')),
                  const SizedBox(width: 8),
                  _actionButton(Icons.delete_outline_rounded, 'Delete',
                      terms.isEmpty || f.catchAll ? null : () => _startSelect('delete'),
                      color: Theme.of(context).colorScheme.error),
                ]),
              if (_mode != null)
                Container(
                  padding: const EdgeInsets.fromLTRB(12, 6, 6, 6),
                  decoration: BoxDecoration(
                    color: Color(f.color).withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: Row(children: [
                    Expanded(
                      child: Text(
                        _selected.isEmpty ? 'Select the ingredients to $_mode' : '${_selected.length} selected',
                        style: const TextStyle(fontWeight: FontWeight.w700),
                      ),
                    ),
                    TextButton(
                      onPressed: () => setState(() {
                        if (_selected.length == terms.length) {
                          _selected.clear();
                        } else {
                          _selected.addAll(terms);
                        }
                      }),
                      child: Text(_selected.length == terms.length ? 'None' : 'All'),
                    ),
                    TextButton(onPressed: _endSelect, child: const Text('Cancel')),
                    FilledButton(
                      style: _mode == 'delete'
                          ? FilledButton.styleFrom(backgroundColor: Theme.of(context).colorScheme.error)
                          : null,
                      onPressed: _selected.isEmpty ? null : () => _next(f),
                      child: Text(_mode == 'delete' ? 'Delete' : 'Next'),
                    ),
                  ]),
                ),
              const SizedBox(height: 10),
              if (typed.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(
                    terms.isEmpty
                        ? 'No words with "$typed" in ${f.name}. Tap + to add it.'
                        : '${terms.length} of ${allTerms.length} words match "$typed"',
                    style: TextStyle(color: context.muted),
                  ),
                ),
              if (allTerms.isEmpty)
                Text('No words yet.', style: TextStyle(color: context.faint))
              else if (terms.isEmpty)
                const SizedBox.shrink()
              else
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final t in terms)
                    _mode != null
                        ? FilterChip(
                            label: Text(t),
                            selected: _selected.contains(t),
                            selectedColor: Color(f.color).withValues(alpha: 0.25),
                            onSelected: (on) => setState(() => on ? _selected.add(t) : _selected.remove(t)),
                          )
                        : t == widget.highlight
                            ? InputChip(
                                key: _highlightKey,
                                label: Text(t, style: const TextStyle(fontWeight: FontWeight.w800)),
                                backgroundColor: context.highlight,
                                side: BorderSide(color: Color(f.color), width: 2),
                                onPressed: () => showIngredientInfoSheet(context, term: t, from: f),
                              )
                            : InputChip(
                                label: Text(t),
                                backgroundColor: Color(f.color).withValues(alpha: 0.1),
                                onPressed: () => showIngredientInfoSheet(context, term: t, from: f),
                              ),
                ]),
            ],
          ),
        );
      },
    );
  }
}

/// Tap on an additive in a product: a view-only description of it, with the
/// four concern levels shown for reference. The current level is marked, but
/// the radio buttons are disabled (greyed): nothing can be changed here.
Future<void> showAdditiveLevelSheet(BuildContext context, AdditiveInfo a) async {
  final appLevel = a.defaultRisk ?? a.risk;
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: ListView(shrinkWrap: true, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: Text(a.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text(
            a.risk == appLevel
                ? 'Concern level: ${a.risk.label.toLowerCase()}.'
                : 'Concern level: ${a.risk.label.toLowerCase()} (your level; '
                    'the app rates it ${appLevel.label.toLowerCase()}).',
            style: TextStyle(color: context.muted),
          ),
        ),
        // View only: no radio buttons (nothing can be changed here). The additive's
        // level is highlighted in its colour; the others are listed plainly for reference.
        for (final r in Risk.values)
          Builder(builder: (context) {
            final on = r == a.risk;
            final c = _riskColor(r);
            return Container(
              margin: const EdgeInsets.symmetric(horizontal: 16, vertical: 3),
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 10),
              decoration: BoxDecoration(
                color: on ? c.withValues(alpha: 0.14) : null,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: on ? c : Colors.transparent, width: 1.5),
              ),
              child: Row(children: [
                Container(width: 10, height: 10, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(r.label + (r == appLevel ? ' (app level)' : ''),
                        style: TextStyle(fontWeight: on ? FontWeight.w800 : FontWeight.w600, fontSize: 15)),
                    const SizedBox(height: 2),
                    Text(r.meaning, style: TextStyle(color: context.muted, fontSize: 13)),
                  ]),
                ),
                if (on) Icon(Icons.check_circle_rounded, color: c),
              ]),
            );
          }),
      ]),
    ),
  );
}

/// Tap on an ingredient in a product: what it is.
Future<void> showIngredientMatchInfo(BuildContext context, IngredientMatch m) =>
    showIngredientInfoSheet(context, term: IngredientFilters.termFor(m), from: m.filter, label: m.text);

/// A short description of one ingredient: which of the user's lists it is in,
/// its additive details if it is one, and a summary from Wikipedia.
Future<void> showIngredientInfoSheet(BuildContext context,
    {required String term, required IngredientFilter from, String? label}) async {
  final t = IngredientFilters.clean(term);
  if (t.isEmpty) return;
  final lists = IngredientFilters.listsWith(AppState.I.filters, t);
  if (!lists.any((f) => f.id == from.id)) lists.insert(0, from); // Unlisted holds it without naming it
  final additive = additiveForIngredient(t);
  final info = IngredientInfoApi.fetch(t);
  await showModalBottomSheet<void>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: ConstrainedBox(
        constraints: BoxConstraints(maxHeight: MediaQuery.of(context).size.height * 0.8),
        child: ListView(shrinkWrap: true, padding: const EdgeInsets.fromLTRB(20, 0, 20, 16), children: [
          Text(label ?? (t[0].toUpperCase() + t.substring(1)),
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
          if (label != null && label.toLowerCase() != t)
            Text('Matched word: "$t"', style: TextStyle(color: context.faint, fontSize: 12)),
          const SizedBox(height: 8),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final f in lists)
              Chip(
                avatar: CircleAvatar(radius: 6, backgroundColor: Color(f.color)),
                label: Text(f.name),
                visualDensity: VisualDensity.compact,
              ),
          ]),
          if (additive != null) ...[
            const SizedBox(height: 12),
            Text('${additive.code}: ${additive.name}', style: const TextStyle(fontWeight: FontWeight.w700)),
            Text('${additive.purpose} · ${additive.risk.label}', style: TextStyle(color: context.muted)),
            const SizedBox(height: 2),
            Text(additive.note),
          ],
          const SizedBox(height: 12),
          FutureBuilder<IngredientInfo?>(
            future: info,
            builder: (context, snap) {
              if (snap.connectionState != ConnectionState.done) {
                return const Padding(
                  padding: EdgeInsets.symmetric(vertical: 12),
                  child:
                      Center(child: SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))),
                );
              }
              final i = snap.data;
              if (i == null) {
                return Text('No description found for this ingredient.', style: TextStyle(color: context.faint));
              }
              return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (i.description != null && i.description!.isNotEmpty)
                  Text(i.description![0].toUpperCase() + i.description!.substring(1),
                      style: const TextStyle(fontWeight: FontWeight.w600)),
                const SizedBox(height: 4),
                Text(i.extract, maxLines: 8, overflow: TextOverflow.ellipsis),
                const SizedBox(height: 4),
                Text('From Wikipedia: ${i.title}', style: TextStyle(color: context.faint, fontSize: 12)),
              ]);
            },
          ),
        ]),
      ),
    ),
  );
}

/// Asks which list(s) to send [terms] to, then moves or copies them.
/// Move: pick one list. Copy: pick one or more lists. Either can make a new list.
/// Shows a message saying where the ingredients are now. Returns true if done.
Future<bool> moveOrCopyIngredients(BuildContext context,
    {required List<String> terms, required IngredientFilter from, required bool move}) async {
  final ts = [for (final t in terms) IngredientFilters.clean(t)]..removeWhere((t) => t.isEmpty);
  if (ts.isEmpty) return false;
  const newId = '__new__';
  final what = ts.length == 1 ? '"${ts.first}"' : '${ts.length} ingredients';
  bool hasAll(IngredientFilter f) => ts.every(f.terms.contains);

  List<String>? targets;
  if (move) {
    // Every list is shown with a radio button, the current list included and
    // selected to start with; pick another list (or New list) and tap Move.
    var choice = from.id;
    final id = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheet) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text('Move $what to…', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text('Now in ${from.name}. Pick the list to move to.', style: TextStyle(color: context.muted)),
            ),
            Flexible(
              child: ListView(shrinkWrap: true, children: [
                // Unlisted is only for words no list names, so it is never a target.
                for (final f in AppState.I.filters.where((f) => !f.catchAll || f.id == from.id))
                  RadioListTile<String>(
                    value: f.id,
                    groupValue: choice,
                    secondary: CircleAvatar(radius: 8, backgroundColor: Color(f.color)),
                    title: Text(f.name),
                    subtitle: f.id == from.id
                        ? const Text('Current list')
                        : hasAll(f)
                            ? const Text('Already here')
                            : null,
                    onChanged: (v) => setSheet(() => choice = v!),
                  ),
                RadioListTile<String>(
                  value: newId,
                  groupValue: choice,
                  secondary: const Icon(Icons.add_rounded),
                  title: const Text('New List'),
                  onChanged: (v) => setSheet(() => choice = v!),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: choice == from.id ? null : () => Navigator.of(context).pop(choice),
                  child: Text(choice == from.id
                      ? 'Move'
                      : choice == newId
                          ? 'Move to a new list'
                          : 'Move to ${AppState.I.filters.firstWhere((f) => f.id == choice).name}'),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
    if (id != null) targets = [id];
  } else {
    final picked = <String>{};
    targets = await showModalBottomSheet<List<String>>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => StatefulBuilder(
        builder: (context, setSheet) => SafeArea(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text('Copy $what to…', style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ),
            Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text('Tick one or more other lists.', style: TextStyle(color: context.muted)),
            ),
            Flexible(
              child: ListView(shrinkWrap: true, children: [
                // Every list, the current one included: it is ticked and locked
                // (copying keeps the words there), so at least one box is always ticked.
                for (final f in AppState.I.filters.where((f) => !f.catchAll || f.id == from.id))
                  CheckboxListTile(
                    controlAffinity: ListTileControlAffinity.leading,
                    secondary: CircleAvatar(radius: 8, backgroundColor: Color(f.color)),
                    title: Text(f.name),
                    subtitle: f.id == from.id
                        ? const Text('Current list (stays ticked)')
                        : hasAll(f)
                            ? const Text('Already here')
                            : null,
                    value: f.id == from.id || hasAll(f) || picked.contains(f.id),
                    onChanged: f.id == from.id || hasAll(f)
                        ? null
                        : (on) => setSheet(() => on == true ? picked.add(f.id) : picked.remove(f.id)),
                  ),
                CheckboxListTile(
                  controlAffinity: ListTileControlAffinity.leading,
                  secondary: const Icon(Icons.add_rounded),
                  title: const Text('New List'),
                  value: picked.contains(newId),
                  onChanged: (on) => setSheet(() => on == true ? picked.add(newId) : picked.remove(newId)),
                ),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 4, 16, 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton(
                  onPressed: picked.isEmpty ? null : () => Navigator.of(context).pop(picked.toList()),
                  child: Text(
                      picked.isEmpty ? 'Copy' : 'Copy to ${picked.length} ${picked.length == 1 ? 'list' : 'lists'}'),
                ),
              ),
            ),
          ]),
        ),
      ),
    );
  }
  if (targets == null || targets.isEmpty || !context.mounted) return false;

  var filters = AppState.I.filters;
  final toIds = <String>[];
  for (final id in targets) {
    if (id == newId) {
      final name = await _askText(context, title: 'New List', label: 'List name', hint: 'e.g. Avoid');
      if (name == null || name.trim().isEmpty || !context.mounted) return false;
      final f = IngredientFilters.newList(filters, name);
      filters = IngredientFilters.withList(filters, f);
      toIds.add(f.id);
    } else {
      toIds.add(id);
    }
  }
  for (final t in ts) {
    if (move) {
      filters = IngredientFilters.moveTerm(filters, t, toIds.first, fromId: from.id);
    } else {
      for (final id in toIds) {
        filters = IngredientFilters.copyTerm(filters, t, id);
      }
    }
  }
  await AppState.I.saveFilters(filters);
  if (!context.mounted) return true;

  final saved = AppState.I.filters;
  final toNames = [for (final id in toIds) saved.firstWhere((f) => f.id == id).name].join(', ');
  final String msg;
  if (ts.length == 1) {
    final now = IngredientFilters.listsWith(saved, ts.first).map((f) => f.name).toList();
    final where = now.length == 1 ? 'Now in ${now.first}.' : 'Now in ${now.length} lists: ${now.join(', ')}.';
    msg = move ? '$what moved from ${from.name} to $toNames. $where' : '$what copied to $toNames. $where';
  } else {
    msg = move
        ? '$what moved from ${from.name} to $toNames: ${ts.join(', ')}.'
        : '$what copied to $toNames (and kept in ${from.name}): ${ts.join(', ')}.';
  }
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(duration: const Duration(seconds: 6), content: Text(msg)));
  // Moved its last words out: offer to delete the now-empty list.
  if (move) await offerDeleteEmptyList(context, from.id);
  return true;
}

/// When the list [id] has no words left (all moved out or removed), asks
/// whether to delete it: **Delete list** or **Keep empty list**. Unlisted is
/// never offered. True when it was deleted.
Future<bool> offerDeleteEmptyList(BuildContext context, String id) async {
  final f = AppState.I.filters.where((x) => x.id == id).firstOrNull;
  if (f == null || f.catchAll || f.terms.isNotEmpty || !context.mounted) return false;
  final ok = await showDialog<bool>(
    context: context,
    builder: (c) => AlertDialog(
      title: Text('"${f.name}" is empty'),
      content: Text('It has no ingredients left, so the list will be deleted.'
          '${f.builtIn ? ' You can add it back later with Reset lists.' : ''}'),
      actions: [
        TextButton(onPressed: () => Navigator.of(c).pop(false), child: const Text('Keep empty list')),
        FilledButton(onPressed: () => Navigator.of(c).pop(true), child: const Text('Delete list')),
      ],
    ),
  );
  if (ok != true || !context.mounted) return false;
  final messenger = ScaffoldMessenger.of(context);
  await AppState.I.saveFilters(IngredientFilters.deleteList(AppState.I.filters, id));
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text('"${f.name}" deleted')));
  return true;
}

/// Saves a copy of [f] online and shows its code and QR code to send on.
Future<void> shareIngredientList(BuildContext context, IngredientFilter f) async {
  if (f.terms.isEmpty) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('Add some ingredients before sharing this list.')));
    return;
  }
  showDialog<void>(
    context: context,
    barrierDismissible: false,
    builder: (_) => const Center(child: CircularProgressIndicator()),
  );
  String? code;
  Object? error;
  try {
    code = await SharedLists.share(f);
  } catch (e) {
    error = e;
  }
  if (!context.mounted) return;
  Navigator.of(context).pop(); // spinner
  if (code == null) {
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not share: $error')));
    return;
  }
  await showShareCodeDialog(context, f, code);
}

/// Shows the code and QR code for a shared list, with a Share button
/// (WhatsApp, SMS, email... through the phone's share sheet).
Future<void> showShareCodeDialog(BuildContext context, IngredientFilter f, String code) => showDialog<void>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text('Share "${f.name}"'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const Text('Anyone with Food Scanner can add a copy of this list: '
                'My Ingredient Rules > Import, then enter the code or scan the QR code. '
                'Their changes won\'t affect yours.'),
            const SizedBox(height: 16),
            Container(
              color: Colors.white,
              padding: const EdgeInsets.all(8),
              child: QrImageView(data: SharedLists.qrData(code), size: 200, backgroundColor: Colors.white),
            ),
            const SizedBox(height: 12),
            SelectableText(code,
                style: TextStyle(fontSize: 30, fontWeight: FontWeight.w800, letterSpacing: 6, color: Color(f.color))),
            Text('${f.terms.length} ingredients', style: TextStyle(color: context.muted)),
          ]),
        ),
        actions: [
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            const Text('How do you want to send it?', style: TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 8),
            FilledButton.icon(
              icon: const Icon(Icons.sms_outlined),
              label: const Text('Text message'),
              onPressed: () => _sendListBy(context, 'sms', f, code),
            ),
            const SizedBox(height: 6),
            FilledButton.tonalIcon(
              icon: const Icon(Icons.email_outlined),
              label: const Text('Email'),
              onPressed: () => _sendListBy(context, 'mailto', f, code),
            ),
            const SizedBox(height: 6),
            OutlinedButton.icon(
              icon: const Icon(Icons.qr_code_2_rounded),
              label: const Text('WhatsApp & more (with QR code)'),
              onPressed: () => _shareListWithQr(f, code),
            ),
            TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Close')),
          ]),
        ],
      ),
    );

/// Opens the phone's Messages ([scheme] `sms`) or email app ([scheme] `mailto`)
/// with the list's code and how to import it filled in. Falls back to the share
/// sheet if that app can't be opened.
Future<void> _sendListBy(BuildContext context, String scheme, IngredientFilter f, String code) async {
  final body = Uri.encodeComponent(SharedLists.shareText([f], code));
  final subject = Uri.encodeComponent('${f.name} ingredient list');
  final uri = Uri.parse(scheme == 'sms' ? 'sms:?body=$body' : 'mailto:?subject=$subject&body=$body');
  final ok = await launchUrl(uri).catchError((_) => false);
  if (!ok) await Share.share(SharedLists.shareText([f], code), subject: '${f.name} ingredient list');
}

/// Shares the list's QR code as a picture, with the code and instructions as text,
/// through the phone's share sheet (WhatsApp, Messages, email, Drive...).
Future<void> _shareListWithQr(IngredientFilter f, String code) async {
  final text = SharedLists.shareText([f], code);
  try {
    final img = await QrPainter(
      data: SharedLists.qrData(code),
      version: QrVersions.auto,
      gapless: true,
      emptyColor: Colors.white,
    ).toImageData(600, format: ui.ImageByteFormat.png);
    if (img == null) throw 'no image';
    await Share.shareXFiles(
      [XFile.fromData(img.buffer.asUint8List(), mimeType: 'image/png', name: 'list_$code.png')],
      text: text,
      subject: '${f.name} ingredient list',
    );
  } catch (_) {
    await Share.share(text, subject: '${f.name} ingredient list');
  }
}

/// "Import a shared list": type the 6-character code, or scan its QR code.
Future<void> showImportListDialog(BuildContext context) async {
  final c = TextEditingController();
  final result = await showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: const Text('Import a Shared List'),
      content: Column(mainAxisSize: MainAxisSize.min, children: [
        Text('Enter the 6-character code someone shared with you, or scan their QR code.',
            style: TextStyle(color: context.muted)),
        const SizedBox(height: 12),
        TextField(
          controller: c,
          autofocus: true,
          textCapitalization: TextCapitalization.characters,
          maxLength: 6,
          style: const TextStyle(fontSize: 22, letterSpacing: 4, fontWeight: FontWeight.w700),
          // Starts empty. The hint used to be a sample code (K7P2QX) in the same big
          // bold letters as a typed code, so the box looked already filled in.
          decoration: InputDecoration(
            hintText: 'Enter the list code',
            hintStyle: TextStyle(fontSize: 16, letterSpacing: 0, fontWeight: FontWeight.w400, color: context.faint),
            counterText: '',
          ),
          onSubmitted: (v) => Navigator.of(context).pop(v),
        ),
        const SizedBox(height: 8),
        TextButton.icon(
          icon: const Icon(Icons.qr_code_scanner_rounded),
          label: const Text('Scan QR code'),
          onPressed: () async {
            final v = await Navigator.of(context)
                .push<String>(MaterialPageRoute(builder: (_) => const ScannerScreen(listQr: true)));
            if (v != null && context.mounted) Navigator.of(context).pop(v);
          },
        ),
      ]),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.of(context).pop(c.text), child: const Text('Find list')),
      ],
    ),
  );
  if (result == null || !context.mounted) return;
  final code = SharedLists.codeFrom(result);
  if (code == null) {
    ScaffoldMessenger.of(context)
        .showSnackBar(const SnackBar(content: Text('That is not a list code (6 letters and numbers).')));
    return;
  }
  await importSharedList(context, code);
}

/// Finds the list(s) shared under [code], shows what's in them, and adds copies.
Future<void> importSharedList(BuildContext context, String code) async {
  List<IngredientFilter> lists = const [];
  Object? error;
  try {
    lists = await SharedLists.fetchAll(code);
  } catch (e) {
    error = e;
  }
  if (!context.mounted) return;
  if (lists.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text(error == null ? 'No list found for code $code.' : 'Could not load the list: $error')));
    return;
  }
  if (lists.length == 1) {
    await _confirmAddList(context, lists.first, 'Shared list · code $code');
    return;
  }
  await _confirmAddLists(context, lists, code);
}

/// Several lists under one code: tick the ones to add (all ticked to start).
Future<void> _confirmAddLists(BuildContext context, List<IngredientFilter> lists, String code) async {
  final picked = {for (var i = 0; i < lists.length; i++) i};
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => StatefulBuilder(
      builder: (context, setState) => AlertDialog(
        title: Text('Add ${lists.length} Lists?'),
        content: SingleChildScrollView(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Text('Code $code', style: TextStyle(color: context.muted)),
            for (var i = 0; i < lists.length; i++)
              CheckboxListTile(
                contentPadding: EdgeInsets.zero,
                value: picked.contains(i),
                onChanged: (v) => setState(() => v == true ? picked.add(i) : picked.remove(i)),
                secondary: CircleAvatar(radius: 8, backgroundColor: Color(lists[i].color)),
                title: Text(lists[i].name),
                subtitle: Text('${lists[i].terms.length} ingredients'),
              ),
          ]),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          FilledButton(
            onPressed: picked.isEmpty ? null : () => Navigator.of(context).pop(true),
            child: Text('Add ${picked.length}'),
          ),
        ],
      ),
    ),
  );
  if (ok != true || !context.mounted) return;
  final names = <String>[];
  for (final i in (picked.toList()..sort())) {
    final added = await SharedLists.addToMine(lists[i]);
    names.add(added.name);
    // New list ids come from the clock: keep them apart.
    await Future.delayed(const Duration(milliseconds: 5));
  }
  if (!context.mounted) return;
  ScaffoldMessenger.of(context)
      .showSnackBar(SnackBar(content: Text('${names.length} lists added: ${names.join(', ')}.')));
}

Future<void> _confirmAddList(BuildContext context, IngredientFilter list, String from) async {
  final ok = await showDialog<bool>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text('Add "${list.name}"?'),
      content: SingleChildScrollView(
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
          Text('$from · ${list.terms.length} ingredients', style: TextStyle(color: context.muted)),
          const SizedBox(height: 10),
          Wrap(spacing: 6, runSpacing: 6, children: [
            for (final t in list.terms.take(40))
              Chip(
                label: Text(t),
                visualDensity: VisualDensity.compact,
                backgroundColor: Color(list.color).withValues(alpha: 0.1),
              ),
            if (list.terms.length > 40) Text('+${list.terms.length - 40} more'),
          ]),
          const SizedBox(height: 10),
          Text('It becomes your own list: change it any way you like.', style: TextStyle(color: context.muted)),
        ]),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('Add list')),
      ],
    ),
  );
  if (ok != true || !context.mounted) return;
  final added = await SharedLists.addToMine(list);
  if (!context.mounted) return;
  ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: Text('"${added.name}" added to your lists with ${added.terms.length} ingredients.')));
  Navigator.of(context).push(MaterialPageRoute(builder: (_) => FilterEditScreen(id: added.id)));
}

/// Ready-made lists to add with one tap, in three sections: Allergies (the 9
/// major US allergens, plus an "Add all" button), Religion & diet (Not halal,
/// Not Jain, Onion & garlic) and Health & lifestyle.
class ListTemplatesScreen extends StatelessWidget {
  const ListTemplatesScreen({super.key});

  Future<void> _addAllAllergies(BuildContext context) async {
    var lists = AppState.I.filters;
    final missing = [
      for (final t in ListTemplates.inGroup(ListTemplates.allergies))
        if (!t.addedIn(lists)) t
    ];
    if (missing.isEmpty) return;
    final ok = await _confirm(context, 'Add ${missing.length} allergy lists?',
        '${missing.map((t) => t.name).join(', ')}.\n\nThey become your own lists: change or remove any of them.');
    if (!ok || !context.mounted) return;
    var n = 0;
    for (final t in missing) {
      lists = IngredientFilters.withList(lists, t.toFilter(lists, n: ++n));
    }
    await AppState.I.saveFilters(lists);
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('${missing.length} allergy lists added: ${missing.map((t) => t.name).join(', ')}.')));
    }
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.I,
      builder: (context, _) {
        final mine = AppState.I.filters;
        final allergyLeft = ListTemplates.inGroup(ListTemplates.allergies).where((t) => !t.addedIn(mine)).length;
        return Scaffold(
          appBar: AppBar(title: const Text('Ready-Made Lists')),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              Padding(
                padding: EdgeInsets.only(bottom: 4),
                child: Text(
                  'Lists to start from. Adding one makes it your own list, so you can change it. '
                  'An ingredient can be in a diet list and an allergy list at the same time (whey: Dairy and Milk). '
                  'They are guides, not religious or medical rulings: labels don\'t always say where an ingredient '
                  '(like gelatin) comes from, so always check the package\'s "Contains" line too.',
                  style: TextStyle(color: context.muted),
                ),
              ),
              for (final g in ListTemplates.groups) ...[
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 18, 4, 6),
                  child: Row(children: [
                    Expanded(child: Text(g, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16))),
                    if (g == ListTemplates.allergies && allergyLeft > 0)
                      TextButton.icon(
                        onPressed: () => _addAllAllergies(context),
                        icon: const Icon(Icons.playlist_add_rounded),
                        label: Text(allergyLeft == 9 ? 'Add all 9' : 'Add the other $allergyLeft'),
                      ),
                  ]),
                ),
                for (final t in ListTemplates.inGroup(g))
                  Container(
                    margin: const EdgeInsets.symmetric(vertical: 4),
                    decoration: BoxDecoration(
                      color: context.card,
                      borderRadius: BorderRadius.circular(14),
                      border: Border(left: BorderSide(color: Color(t.color), width: 5)),
                    ),
                    child: ListTile(
                      title: Text(t.name, style: TextStyle(fontWeight: FontWeight.w700, color: Color(t.color))),
                      subtitle: Text('${t.about}\n${t.terms.length} ingredients: ${t.terms.take(5).join(', ')}…'),
                      isThreeLine: true,
                      trailing: t.addedIn(mine)
                          ? const Chip(label: Text('Added'), visualDensity: VisualDensity.compact)
                          : const Icon(Icons.add_circle_outline_rounded),
                      onTap: t.addedIn(mine)
                          ? null
                          : () => _confirmAddList(context, t.toFilter(AppState.I.filters), 'Ready-made list'),
                    ),
                  ),
              ],
            ],
          ),
        );
      },
    );
  }
}

Future<String?> _askText(BuildContext context,
    {required String title, required String label, String? hint, String initial = ''}) {
  final c = TextEditingController(text: initial);
  return showDialog<String>(
    context: context,
    builder: (context) => AlertDialog(
      title: Text(title),
      content: TextField(
        controller: c,
        autofocus: true,
        textCapitalization: TextCapitalization.sentences,
        decoration: InputDecoration(labelText: label, hintText: hint),
        onSubmitted: (v) => Navigator.of(context).pop(v),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(context).pop(), child: const Text('Cancel')),
        FilledButton(onPressed: () => Navigator.of(context).pop(c.text), child: const Text('Save')),
      ],
    ),
  );
}

/// Asks, then deletes the list [f] (any list but Unlisted). Its words that no
/// other list has move to Unlisted. An app list (Non-Veg, Egg...) can be added
/// back with Reset lists. True when it was deleted.
Future<bool> deleteIngredientList(BuildContext context, IngredientFilter f) async {
  if (f.catchAll) return false;
  final before = AppState.I.filters;
  final only = f.terms.where((t) => IngredientFilters.listsWith(before, t).every((x) => x.id == f.id)).toList();
  // Primary ingredients only in this list move to Unlisted; words the user added
  // themselves are permanently deleted.
  final primary = await CatalogApi.primaryWords(only);
  if (!context.mounted) return false;
  final toUnlisted = only.where((t) => primary == null || primary.contains(t.toLowerCase())).length;
  final gone = only.length - toUnlisted;
  final ok = await _confirm(
      context,
      'Delete "${f.name}"?',
      [
        if (only.isEmpty) 'Its ingredients are all in your other lists too, so they stay there.',
        if (toUnlisted > 0)
          '$toUnlisted primary ${toUnlisted == 1 ? 'ingredient is' : 'ingredients are'} only in this list and will move to Unlisted.',
        if (gone > 0)
          '$gone ${gone == 1 ? 'ingredient' : 'ingredients'} you added ${gone == 1 ? 'is' : 'are'} only in this list and '
              'will be permanently deleted (in no list).',
        if (f.builtIn) 'You can add it back later with Reset lists.',
      ].join(' '));
  if (!ok || !context.mounted) return false;
  final messenger = ScaffoldMessenger.of(context);
  await AppState.I.saveFilters(IngredientFilters.deleteList(AppState.I.filters, f.id, primary: primary));
  messenger
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(
        content: Text([
      '"${f.name}" deleted.',
      if (toUnlisted > 0) '$toUnlisted ${toUnlisted == 1 ? 'ingredient' : 'ingredients'} moved to Unlisted.',
      if (gone > 0) '$gone ${gone == 1 ? 'ingredient' : 'ingredients'} you added permanently deleted.',
    ].join(' '))));
  return true;
}

Future<bool> _confirm(BuildContext context, String title, String text) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: SingleChildScrollView(child: Text(text)),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('OK')),
        ],
      ),
    ) ??
    false;

/// Concern-level colours, the same as the additive rows on a product.
Color _riskColor(Risk r) => switch (r) {
      Risk.none => const Color(0xFF1E9E4A),
      Risk.limited => const Color(0xFF7CC242),
      Risk.moderate => const Color(0xFFF29A2E),
      Risk.high => const Color(0xFFE0453A),
    };
