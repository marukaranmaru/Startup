import 'package:flutter/material.dart';

import '../services/catalog.dart';
import '../services/ingredient_filters.dart';
import '../theme.dart';

/// Colour of the New Ingredients system list (same as the New Ingredients group).
const newIngredientsColor = Color(0xFF00897B);

/// **New/Unlisted** system list page (Dec 2026; the list was "Unlisted"), opened
/// from Manage Ingredient Rules.
/// Read-only for everyone: when a barcode scan or an ingredients photo has an
/// ingredient that's on none of the lists and that the database doesn't know, it's
/// added here (as 'pending') and shown under *New Ingredients* on the product.
/// An admin reviews each one (Admin > New Ingredients): **Approve** makes it a
/// permanent ingredient, **Reject** removes it (e.g. misread text).
class NewIngredientsScreen extends StatefulWidget {
  final IngredientFilter? list;
  const NewIngredientsScreen({super.key, this.list});

  @override
  State<NewIngredientsScreen> createState() => _NewIngredientsScreenState();
}

class _NewIngredientsScreenState extends State<NewIngredientsScreen> {
  late Future<List<String>?> _names = CatalogApi.pendingIngredients();

  Future<void> _refresh() async {
    final f = CatalogApi.pendingIngredients();
    setState(() => _names = f);
    await f;
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        appBar: AppBar(title: Text(widget.list?.name ?? IngredientFilters.unlistedName)),
        body: RefreshIndicator(
          onRefresh: _refresh,
          child: FutureBuilder<List<String>?>(
            future: _names,
            builder: (context, snap) {
              final names = snap.data;
              return ListView(padding: const EdgeInsets.fromLTRB(16, 12, 16, 24), children: [
                const NewIngredientsNote(),
                const SizedBox(height: 16),
                if (snap.connectionState != ConnectionState.done)
                  const Padding(
                    padding: EdgeInsets.all(24),
                    child: Center(child: CircularProgressIndicator()),
                  )
                else if (names == null)
                  Text('Could not load the list. Pull down to try again.', style: TextStyle(color: context.muted))
                else if (names.isEmpty)
                  Text('No new ingredients waiting for review.', style: TextStyle(color: context.muted))
                else ...[
                  Text('New: ${names.length} waiting for review',
                      style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                  const SizedBox(height: 8),
                  Wrap(spacing: 6, runSpacing: 6, children: [
                    for (final n in names)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        decoration: BoxDecoration(
                          color: newIngredientsColor.withValues(alpha: 0.10),
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: newIngredientsColor.withValues(alpha: 0.45)),
                        ),
                        child: Text(n, style: const TextStyle(fontSize: 13)),
                      ),
                  ]),
                ],
              ]);
            },
          ),
        ),
      );
}

/// What the New Ingredients system list is (locked, reviewed by an admin).
class NewIngredientsNote extends StatelessWidget {
  const NewIngredientsNote({super.key});

  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: newIngredientsColor.withValues(alpha: 0.08),
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: newIngredientsColor.withValues(alpha: 0.3)),
        ),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          const Icon(Icons.lock_outline_rounded, color: newIngredientsColor, size: 20),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              'System list: no one can edit it. Ingredients found in a scan or an ingredients photo '
              'that are on none of the lists come here, and show under New/Unlisted on the product. '
              'New ones (not in our database yet) are listed below. '
              'An admin reviews each one: approved ones become permanent ingredients, rejected ones are removed.',
              style: TextStyle(color: context.muted, fontSize: 13, height: 1.35),
            ),
          ),
        ]),
      );
}
