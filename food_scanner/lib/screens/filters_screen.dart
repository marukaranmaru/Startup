import 'package:flutter/material.dart';

import '../services/additives.dart';
import '../services/app_state.dart';
import '../services/ingredient_filters.dart';
import '../widgets/mic_button.dart';

/// "My ingredient lists": the user's own lists (Non-veg, Egg, Dairy, Vegetarian,
/// Vegan and any they add). Each ingredient on a product goes into the first list
/// that names it; anything not named goes to Vegan.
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
    final name = await _askText(context, title: 'New list', label: 'List name', hint: 'e.g. Onion & garlic');
    if (name == null || name.trim().isEmpty) return;
    final list = AppState.I.filters;
    final f = IngredientFilters.newList(list, name);
    // New lists go just above Vegan.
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
              MicButton(controller: _search, onChanged: _setQuery),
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
        Text('"$q" is not in any of your lists.', style: const TextStyle(color: Colors.black54)),
        const SizedBox(height: 4),
        const Text('Ingredients no list names are counted as Vegan.', style: TextStyle(color: Colors.black45)),
      ]);
    }
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 96),
      children: [
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Text(
            'Found in ${found.length} ${found.length == 1 ? 'list' : 'lists'}. Tap a word to open its list.',
            style: const TextStyle(color: Colors.black54),
          ),
        ),
        for (final (f, words) in found)
          Container(
            margin: const EdgeInsets.symmetric(vertical: 4),
            padding: const EdgeInsets.fromLTRB(14, 10, 14, 12),
            decoration: BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.circular(14),
              border: Border(left: BorderSide(color: Color(f.color), width: 5)),
            ),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              InkWell(
                onTap: () => Navigator.of(context).push(MaterialPageRoute(
                    builder: (_) => FilterEditScreen(id: f.id, highlight: words.first))),
                child: Row(children: [
                  Expanded(
                    child: Text(f.name,
                        style: TextStyle(fontWeight: FontWeight.w700, color: Color(f.color), fontSize: 15)),
                  ),
                  const Icon(Icons.chevron_right_rounded, color: Colors.black38),
                ]),
              ),
              const SizedBox(height: 6),
              Wrap(spacing: 6, runSpacing: 6, children: [
                for (final w in words)
                  ActionChip(
                    label: Text(w, style: const TextStyle(fontWeight: FontWeight.w700)),
                    backgroundColor: const Color(0xFFFFE082),
                    side: BorderSide(color: Color(f.color), width: 1.5),
                    onPressed: () => Navigator.of(context).push(MaterialPageRoute(
                        builder: (_) => FilterEditScreen(id: f.id, highlight: w))),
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

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.I,
      builder: (context, _) {
        final list = AppState.I.filters;
        return Scaffold(
          appBar: AppBar(title: const Text('My ingredient lists')),
          floatingActionButton: FloatingActionButton.extended(
            onPressed: () => _add(context),
            icon: const Icon(Icons.add_rounded),
            label: const Text('New list'),
          ),
          body: Column(children: [
            _searchBox(),
            Expanded(
              child: _query.trim().isNotEmpty
                  ? _results(list)
                  : ReorderableListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
            buildDefaultDragHandles: false,
            onReorder: _reorder,
            header: const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text(
                'Ingredients on every product are sorted into these lists and shown in this order. '
                'Drag the handle to change the order. '
                'Anything no list names goes to Vegan (plant foods). Tap a list to change its words or colour. '
                'An ingredient can be in more than one list. '
                'It only changes your lists.',
                style: TextStyle(color: Colors.black54),
              ),
            ),
            itemCount: list.length,
            itemBuilder: (context, i) {
              final f = list[i];
              return Container(
                key: ValueKey(f.id),
                margin: const EdgeInsets.symmetric(vertical: 4),
                decoration: BoxDecoration(
                  color: Colors.white,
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
                        ? 'Everything not in another list${f.terms.isEmpty ? '' : ', plus ${f.terms.length} words'}'
                        : '${f.terms.length} ${f.terms.length == 1 ? 'word' : 'words'}'
                            '${f.terms.isEmpty ? '' : ': ${f.terms.take(4).join(', ')}${f.terms.length > 4 ? '…' : ''}'}',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  trailing: ReorderableDragStartListener(
                    index: i,
                    child: const Padding(
                      padding: EdgeInsets.all(8),
                      child: Icon(Icons.drag_handle_rounded),
                    ),
                  ),
                  onTap: () => Navigator.of(context)
                      .push(MaterialPageRoute(builder: (_) => FilterEditScreen(id: f.id))),
                ),
              );
            },
            footer: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              const SizedBox(height: 20),
              const Text('My additive levels', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 4),
              Text(
                AppState.I.additiveLevels.isEmpty
                    ? "Additives use the app's concern levels: No, Limited, Moderate or High concern. "
                        'Tap an additive on any product to set your own level.'
                    : "Your own levels win over the app's. Tap the x to go back to the app's level.",
                style: const TextStyle(color: Colors.black54),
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
  final _highlightKey = GlobalKey();

  @override
  void initState() {
    super.initState();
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
    super.dispose();
  }

  IngredientFilter? get _f {
    for (final f in AppState.I.filters) {
      if (f.id == widget.id) return f;
    }
    return null;
  }

  Future<void> _addWord() async {
    final t = IngredientFilters.clean(_word.text);
    if (t.isEmpty) return;
    final f = _f!;
    if (f.terms.contains(t)) {
      _word.clear();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('"$t" is already in ${f.name}')));
      return;
    }
    // An ingredient can be in several lists: adding it here keeps it in the others.
    await AppState.I.saveFilters(IngredientFilters.copyTerm(AppState.I.filters, t, widget.id));
    _word.clear();
    if (mounted) {
      final names = IngredientFilters.listsWith(AppState.I.filters, t).map((x) => x.name).toList();
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(
          content: Text(names.length > 1
              ? '"$t" added to ${f.name}. Now in ${names.length} lists: ${names.join(', ')}'
              : '"$t" added to ${f.name}')));
    }
  }

  Future<void> _removeWord(String t) async {
    final f = _f!;
    await AppState.I.saveFilters([
      for (final x in AppState.I.filters)
        x.id == f.id ? x.copyWith(terms: x.terms.where((w) => w != t).toList()) : x,
    ]);
  }

  Future<void> _setColor(int c) => AppState.I.saveFilters([
        for (final x in AppState.I.filters) x.id == widget.id ? x.copyWith(color: c) : x,
      ]);

  Future<void> _rename() async {
    final f = _f!;
    final name = await _askText(context, title: 'Rename list', label: 'List name', initial: f.name);
    if (name == null || name.trim().isEmpty) return;
    await AppState.I.saveFilters([
      for (final x in AppState.I.filters) x.id == f.id ? x.copyWith(name: name.trim()) : x,
    ]);
  }

  Future<void> _delete() async {
    final f = _f!;
    final ok = await _confirm(context, 'Delete "${f.name}"?', 'Its ingredients will go to the other lists or Vegan.');
    if (!ok) return;
    await AppState.I.saveFilters(AppState.I.filters.where((x) => x.id != f.id).toList());
    if (mounted) Navigator.of(context).pop();
  }

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.I,
      builder: (context, _) {
        final f = _f;
        if (f == null) return const Scaffold(body: SizedBox());
        final terms = [...f.terms]..sort();
        return Scaffold(
          appBar: AppBar(
            title: Text(f.name),
            actions: [
              IconButton(tooltip: 'Rename', icon: const Icon(Icons.edit_outlined), onPressed: _rename),
              if (f.builtIn)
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
                )
              else
                IconButton(tooltip: 'Delete list', icon: const Icon(Icons.delete_outline_rounded), onPressed: _delete),
            ],
          ),
          body: ListView(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
            children: [
              Text(
                f.catchAll
                    ? 'Vegan gets every ingredient that no other list names (plant foods). Words here are '
                        'taken out of the other lists, and protect plant foods like "peanut butter" '
                        'from matching "butter".'
                    : 'Ingredients that contain any of these words go in ${f.name}. '
                        'A word can be in more than one list. Tap a word to move or copy it to another list.',
                style: const TextStyle(color: Colors.black54),
              ),
              const SizedBox(height: 14),
              const Text('Colour', style: TextStyle(fontWeight: FontWeight.w700)),
              const SizedBox(height: 8),
              Wrap(spacing: 10, runSpacing: 10, children: [
                for (final c in IngredientFilters.colors)
                  InkWell(
                    customBorder: const CircleBorder(),
                    onTap: () => _setColor(c),
                    child: Container(
                      width: 36,
                      height: 36,
                      decoration: BoxDecoration(
                        color: Color(c),
                        shape: BoxShape.circle,
                        border: Border.all(
                            color: c == f.color ? Colors.black87 : Colors.transparent, width: 3),
                      ),
                      child: c == f.color ? const Icon(Icons.check_rounded, color: Colors.white, size: 20) : null,
                    ),
                  ),
              ]),
              const SizedBox(height: 16),
              TextField(
                controller: _word,
                textInputAction: TextInputAction.done,
                onSubmitted: (_) => _addWord(),
                decoration: InputDecoration(
                  hintText: 'Type or say a word, e.g. honey',
                  prefixIcon: const Icon(Icons.add_rounded),
                  suffixIcon: Row(mainAxisSize: MainAxisSize.min, children: [
                    MicButton(controller: _word),
                    IconButton(tooltip: 'Add', icon: const Icon(Icons.check_rounded), onPressed: _addWord),
                  ]),
                ),
              ),
              const SizedBox(height: 14),
              if (terms.isEmpty)
                const Text('No words yet.', style: TextStyle(color: Colors.black45))
              else
                Wrap(spacing: 6, runSpacing: 6, children: [
                  for (final t in terms)
                    t == widget.highlight
                        ? InputChip(
                            key: _highlightKey,
                            label: Text(t, style: const TextStyle(fontWeight: FontWeight.w800)),
                            backgroundColor: const Color(0xFFFFE082),
                            side: BorderSide(color: Color(f.color), width: 2),
                            onPressed: () => showIngredientActionsSheet(context, term: t, from: f),
                            onDeleted: () => _removeWord(t),
                          )
                        : InputChip(
                            label: Text(t),
                            backgroundColor: Color(f.color).withValues(alpha: 0.1),
                            onPressed: () => showIngredientActionsSheet(context, term: t, from: f),
                            onDeleted: () => _removeWord(t),
                          ),
                ]),
            ],
          ),
        );
      },
    );
  }
}

/// Lets the user pick their own concern level for one additive.
Future<void> showAdditiveLevelSheet(BuildContext context, AdditiveInfo a) async {
  final appLevel = a.defaultRisk ?? a.risk;
  final picked = await showModalBottomSheet<String>(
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
            'The app rates it ${appLevel.label.toLowerCase()}. How concerning is it for you? '
            'Your choice is used on every product and in your score.',
            style: const TextStyle(color: Colors.black54),
          ),
        ),
        for (final r in Risk.values)
          RadioListTile<String>(
            value: r.name,
            groupValue: a.risk.name,
            title: Text(r.label + (r == appLevel ? ' (app level)' : '')),
            subtitle: Text(r.meaning),
            onChanged: (v) => Navigator.of(context).pop(v),
          ),
      ]),
    ),
  );
  if (picked == null) return;
  final r = RiskText.parse(picked)!;
  await AppState.I.setAdditiveLevel(a.key, r == appLevel ? null : r);
}

/// Tap on an ingredient in a product: move or copy it to another list.
Future<void> showMoveIngredientSheet(BuildContext context, IngredientMatch m) =>
    showIngredientActionsSheet(context, term: IngredientFilters.termFor(m), from: m.filter, label: m.text);

/// Move or copy one ingredient word from the list [from] to another list (or a
/// new one), then says where it is now. Applies to every product, for this user only.
Future<void> showIngredientActionsSheet(BuildContext context,
    {required String term, required IngredientFilter from, String? label}) async {
  final t = IngredientFilters.clean(term);
  if (t.isEmpty) return;
  final inLists = IngredientFilters.listsWith(AppState.I.filters, t).map((f) => f.name).toList();
  if (!inLists.contains(from.name)) inLists.insert(0, from.name); // Vegan holds it without naming it
  final action = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    builder: (context) => SafeArea(
      child: ListView(shrinkWrap: true, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 4),
          child: Text(label ?? t, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text(
            '"$t" is in ${inLists.join(', ')}. Changes apply to every product, for you only.',
            style: const TextStyle(color: Colors.black54),
          ),
        ),
        ListTile(
          leading: const Icon(Icons.drive_file_move_outline),
          title: const Text('Move'),
          subtitle: Text('Take it out of ${from.name} and put it in another list'),
          onTap: () => Navigator.of(context).pop('move'),
        ),
        ListTile(
          leading: const Icon(Icons.copy_rounded),
          title: const Text('Copy'),
          subtitle: Text('Keep it in ${from.name} and also add it to another list'),
          onTap: () => Navigator.of(context).pop('copy'),
        ),
        ListTile(
          leading: const Icon(Icons.tune_rounded),
          title: const Text('Edit my lists'),
          onTap: () => Navigator.of(context).pop('edit'),
        ),
      ]),
    ),
  );
  if (action == null || !context.mounted) return;
  if (action == 'edit') {
    Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FiltersScreen()));
    return;
  }
  final move = action == 'move';

  // Pick the list: every current list except this one, or a new list.
  final target = await showModalBottomSheet<String>(
    context: context,
    showDragHandle: true,
    isScrollControlled: true,
    builder: (context) => SafeArea(
      child: ListView(shrinkWrap: true, children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
          child: Text('${move ? 'Move' : 'Copy'} "$t" to…',
              style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        ),
        for (final f in AppState.I.filters)
          if (f.id != from.id)
            ListTile(
              leading: CircleAvatar(radius: 8, backgroundColor: Color(f.color)),
              title: Text(f.name),
              trailing: f.terms.contains(t)
                  ? const Text('Already here', style: TextStyle(color: Colors.black45))
                  : null,
              enabled: move || !f.terms.contains(t),
              onTap: () => Navigator.of(context).pop(f.id),
            ),
        ListTile(
          leading: const Icon(Icons.add_rounded),
          title: const Text('New list'),
          onTap: () => Navigator.of(context).pop('__new__'),
        ),
      ]),
    ),
  );
  if (target == null || !context.mounted) return;

  var filters = AppState.I.filters;
  var toId = target;
  if (target == '__new__') {
    final name = await _askText(context, title: 'New list', label: 'List name', hint: 'e.g. Avoid');
    if (name == null || name.trim().isEmpty || !context.mounted) return;
    final f = IngredientFilters.newList(filters, name);
    filters = IngredientFilters.withList(filters, f);
    toId = f.id;
  }
  if (move) {
    filters = IngredientFilters.moveTerm(filters, t, toId, fromId: from.id);
  } else {
    // Vegan holds words no list names without listing them; name it there so
    // the copy keeps it in Vegan too.
    if (from.catchAll) filters = IngredientFilters.copyTerm(filters, t, from.id);
    filters = IngredientFilters.copyTerm(filters, t, toId);
  }
  await AppState.I.saveFilters(filters);
  if (!context.mounted) return;
  final toName = AppState.I.filters.firstWhere((f) => f.id == toId).name;
  final now = IngredientFilters.listsWith(AppState.I.filters, t).map((f) => f.name).toList();
  final where = now.length == 1 ? 'Now in $toName.' : 'Now in ${now.length} lists: ${now.join(', ')}.';
  ScaffoldMessenger.of(context).showSnackBar(SnackBar(
    duration: const Duration(seconds: 5),
    content: Text(move
        ? '"$t" moved from ${from.name} to $toName. $where'
        : '"$t" copied to $toName. $where'),
  ));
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

Future<bool> _confirm(BuildContext context, String title, String text) async =>
    await showDialog<bool>(
      context: context,
      builder: (context) => AlertDialog(
        title: Text(title),
        content: Text(text),
        actions: [
          TextButton(onPressed: () => Navigator.of(context).pop(false), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.of(context).pop(true), child: const Text('OK')),
        ],
      ),
    ) ??
    false;
