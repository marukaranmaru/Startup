import 'package:flutter/material.dart';

import '../models/product.dart';
import '../services/app_state.dart';
import '../theme.dart';
import '../widgets/score_badge.dart';
import 'result_screen.dart';

/// Favourites: the products the user saved with the heart on a product page,
/// newest first. Tap one to open it; the heart removes it (with Undo).
/// Saved in the account (`favorites` table) or on the phone for guests.
class FavoritesScreen extends StatelessWidget {
  const FavoritesScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Favourites')),
      body: ListenableBuilder(
        listenable: AppState.I,
        builder: (context, _) {
          final favs = AppState.I.favorites;
          if (favs.isEmpty) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(32),
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.favorite_border_rounded, size: 56, color: context.faintest),
                  const SizedBox(height: 12),
                  Text('No favourites yet', style: Theme.of(context).textTheme.titleMedium),
                  const SizedBox(height: 6),
                  Text('Tap the heart at the top of a product page to save it here.',
                      textAlign: TextAlign.center, style: TextStyle(color: context.muted)),
                ]),
              ),
            );
          }
          return ListView.builder(
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
            itemCount: favs.length,
            itemBuilder: (context, i) => _FavoriteTile(entry: favs[i]),
          );
        },
      ),
    );
  }
}

class _FavoriteTile extends StatelessWidget {
  final ScanEntry entry;
  const _FavoriteTile({required this.entry});

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.symmetric(vertical: 4),
        decoration: BoxDecoration(color: context.card, borderRadius: BorderRadius.circular(16)),
        child: ListTile(
          contentPadding: const EdgeInsets.only(left: 12, right: 4, top: 4, bottom: 4),
          leading: ProductThumb(url: entry.imageUrl, size: 48),
          title: Text(entry.productName,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600)),
          subtitle: Text(entry.brand.isEmpty ? entry.barcode : entry.brand,
              maxLines: 1, overflow: TextOverflow.ellipsis),
          trailing: Row(mainAxisSize: MainAxisSize.min, children: [
            ScoreChip(score: entry.score),
            IconButton(
              tooltip: 'Remove from Favourites',
              icon: const Icon(Icons.favorite_rounded, color: Color(0xFFE0453A)),
              onPressed: () async {
                await AppState.I.toggleFavorite(entry);
                if (!context.mounted) return;
                ScaffoldMessenger.of(context)
                  ..hideCurrentSnackBar()
                  ..showSnackBar(SnackBar(
                    content: Text('"${entry.productName}" removed from Favourites.'),
                    action: SnackBarAction(label: 'Undo', onPressed: () => AppState.I.toggleFavorite(entry)),
                  ));
              },
            ),
          ]),
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => ResultScreen(barcode: entry.barcode, browse: true))),
        ),
      );
}
