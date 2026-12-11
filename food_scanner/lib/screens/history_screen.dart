import 'package:flutter/material.dart';

import '../models/product.dart';
import '../services/app_state.dart';
import '../widgets/score_badge.dart';
import 'result_screen.dart';
import '../theme.dart';
import '../services/bug_report.dart';

class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return ListenableBuilder(
      listenable: AppState.I,
      builder: (context, _) {
        final s = AppState.I;
        final avg = s.history.isEmpty
            ? 0
            : (s.history.map((e) => e.score).reduce((a, b) => a + b) / s.history.length).round();
        return Scaffold(
          appBar: AppBar(
            title: const Text('History'),
            actions: [
              const ReportBugButton(screen: 'History'),
              if (s.history.isNotEmpty)
                IconButton(
                  tooltip: 'Clear history',
                  icon: const Icon(Icons.delete_outline_rounded),
                  onPressed: () async {
                    final ok = await showDialog<bool>(
                      context: context,
                      builder: (c) => AlertDialog(
                        title: const Text('Clear History?'),
                        content: const Text('This removes all your saved scans.'),
                        actions: [
                          TextButton(onPressed: () => Navigator.pop(c, false), child: const Text('Cancel')),
                          FilledButton(onPressed: () => Navigator.pop(c, true), child: const Text('Clear')),
                        ],
                      ),
                    );
                    if (ok == true) await AppState.I.clearHistory();
                  },
                ),
            ],
          ),
          body: s.history.isEmpty
              ? Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(
                      s.guest
                          ? 'Your scans are saved on this phone. Create an account to keep them on any device.'
                          : 'Your scanned products will show up here.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: context.muted),
                    ),
                  ),
                )
              : ListView(
                  padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
                  children: [
                    Container(
                      padding: const EdgeInsets.all(16),
                      margin: const EdgeInsets.only(bottom: 8),
                      decoration: BoxDecoration(
                        color: context.card,
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Row(children: [
                        ScoreRing(score: avg, size: 64),
                        const SizedBox(width: 16),
                        Expanded(
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            Text('${s.history.length} products scanned',
                                style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                            const SizedBox(height: 4),
                            Text('Average score $avg/100',
                                style: TextStyle(color: context.muted)),
                            if (s.guest)
                              Text('Guest mode: saved on this phone only', style: TextStyle(color: context.amberText)),
                          ]),
                        ),
                      ]),
                    ),
                    for (final h in s.history) HistoryTile(entry: h),
                  ],
                ),
        );
      },
    );
  }
}

class HistoryTile extends StatelessWidget {
  final ScanEntry entry;
  const HistoryTile({super.key, required this.entry});

  String _ago(DateTime t) {
    final d = DateTime.now().difference(t);
    if (d.inMinutes < 1) return 'just now';
    if (d.inMinutes < 60) return '${d.inMinutes} min ago';
    if (d.inHours < 24) return '${d.inHours} h ago';
    if (d.inDays == 1) return 'yesterday';
    return '${d.inDays} days ago';
  }

  @override
  Widget build(BuildContext context) => Container(
        margin: const EdgeInsets.symmetric(vertical: 3),
        decoration: BoxDecoration(color: context.card, borderRadius: BorderRadius.circular(12), border: Border.all(color: context.line)),
        child: ListTile(
          dense: true,
          contentPadding: const EdgeInsets.symmetric(horizontal: 10, vertical: 0),
          leading: ProductThumb(url: entry.imageUrl, size: 40),
          title: Text(entry.productName,
              maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w600, fontSize: 14)),
          subtitle: Text('${entry.brand.isEmpty ? entry.barcode : entry.brand} · ${_ago(entry.scannedAt)}'),
          trailing: ScoreChip(score: entry.score),
          onTap: () => Navigator.of(context)
              .push(MaterialPageRoute(builder: (_) => ResultScreen(barcode: entry.barcode, browse: true))),
        ),
      );
}
