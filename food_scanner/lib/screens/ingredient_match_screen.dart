import 'dart:io';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../services/app_state.dart';
import '../services/catalog.dart';
import '../services/ingredient_filters.dart';
import '../services/label_reader.dart';
import '../services/ocr.dart';
import '../theme.dart';
import '../widgets/raw_text_card.dart';
import 'filters_screen.dart';
import 'label_camera_screen.dart';
import 'label_scan_screen.dart';
import 'result_screen.dart';

/// Scan Ingredients, step 2: the ingredients photo is read and checked against
/// the user's ingredient lists. Shows the ingredients that are on their lists
/// (grouped by list, Alert lists as banners on top), the rest folded under
/// "Not on your lists", and a **Raw Ingredient Text** link with the text exactly
/// as the phone read it.
///
/// **Retake** pops with `true` (the opener reopens the camera for the
/// ingredients). **Next** opens the camera for the Nutrition Facts and then the
/// product photo (each can be skipped), then the product name prompt and the
/// health result, as before.
class IngredientMatchScreen extends StatefulWidget {
  final String photo;
  /// Set when a barcode scan found nothing: the submission is saved under it.
  final String? barcode;
  const IngredientMatchScreen({super.key, required this.photo, this.barcode});

  @override
  State<IngredientMatchScreen> createState() => _IngredientMatchScreenState();
}

class _IngredientMatchScreenState extends State<IngredientMatchScreen> {
  bool _reading = true;
  String _raw = '';
  String _ingredients = '';
  String _contains = '';
  List<String> _items = const [];
  /// Buzzed once for Alert lists, so the result page doesn't buzz again.
  bool _buzzed = false;
  /// Review status per ingredient (CatalogApi.ingredientReview): 'pending' ones on
  /// no list show under New Ingredients; 'rejected' ones are left out.
  Map<String, String>? _review;

  @override
  void initState() {
    super.initState();
    _read();
  }

  Future<void> _read() async {
    String raw = '';
    try {
      raw = await Ocr.read(widget.photo);
    } catch (_) {}
    if (!mounted) return;
    final ingredients = LabelReader.extractIngredients(raw);
    final contains = LabelReader.extractContains(raw);
    setState(() {
      _raw = raw;
      _ingredients = ingredients;
      _contains = contains;
      _items = LabelReader.buildProduct(name: '', ingredients: ingredients, contains: contains).listItems;
      _reading = false;
    });
    // Ingredients nobody knows yet are added to the New Ingredients system list.
    CatalogApi.ingredientReview(_items).then((r) {
      if (mounted && r != null) setState(() => _review = r);
    });
    if (IngredientFilters.alertsFor(_items, AppState.I.filters).isNotEmpty) {
      _buzzed = true;
      alertVibrate();
    }
  }

  void _retake() => Navigator.of(context).pop(true);

  /// Camera for the Nutrition Facts, then the product photo; then the name
  /// prompt and the result. Backing out of the camera stays on this page.
  Future<void> _next() async {
    final nav = Navigator.of(context);
    final rest = await nav.push<LabelPhotos>(
        MaterialPageRoute(builder: (_) => const LabelCameraScreen(startStep: 2)));
    if (rest == null || !mounted) return;
    nav.pushReplacement(MaterialPageRoute(
      builder: (_) => LabelScanScreen(
        ingredientsPhoto: widget.photo,
        ingredientsRawText: _raw,
        nutritionPhoto: rest.nutrition,
        productPhoto: rest.product,
        barcode: widget.barcode,
        autoSubmit: true,
        ingredientsChecked: true,
        alertBuzzed: _buzzed,
      ),
    ));
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: const Text('Your Ingredients')),
      body: _reading
          ? ListView(padding: const EdgeInsets.fromLTRB(16, 4, 16, 24), children: [
              _PhotoPreview(path: widget.photo, reading: true),
              const SizedBox(height: 18),
              Center(
                child: Text('Checking the ingredients against your lists…',
                    style: t.bodyMedium!.copyWith(color: context.muted)),
              ),
            ])
          : ListenableBuilder(
              // Rebuilds when the user changes their lists (My lists).
              listenable: AppState.I,
              builder: (context, _) => _body(context),
            ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: Row(children: [
            Expanded(
              child: OutlinedButton.icon(
                onPressed: _retake,
                icon: const Icon(Icons.replay_rounded),
                label: const Text('Retake'),
              ),
            ),
            const SizedBox(width: 12),
            Expanded(
              child: FilledButton.icon(
                onPressed: _reading ? null : _next,
                icon: const Icon(Icons.arrow_forward_rounded),
                label: const Text('Next'),
              ),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _body(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final filters = AppState.I.filters;
    final nothingRead = _ingredients.trim().isEmpty && _contains.trim().isEmpty;
    final alerts = IngredientFilters.alertsFor(_items, filters);
    final onLists = IngredientFilters.onLists(_items, filters);
    final r = _review ?? const <String, String>{};
    // On none of the lists: the New/Unlisted system list (rejected ones left out).
    final others = IngredientFilters.notOnLists(_items, filters).where((i) => r[i] != 'rejected').toList();
    final matched = {for (final (_, ms) in onLists) for (final m in ms) m.text.toLowerCase()}.length;

    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
      children: [
        // The photo that was read, so the user can see if it's clear enough or retake it.
        _PhotoPreview(path: widget.photo, reading: false),
        const SizedBox(height: 6),
        Text('Is the whole ingredients list in the photo and sharp? If not, tap Retake.',
            style: t.bodySmall!.copyWith(color: context.faint)),
        const SizedBox(height: 14),
        Text(
          nothingRead
              ? 'No ingredients could be read from the photo.'
              : '$matched of ${_items.length} ingredients are on your lists',
          style: t.titleMedium!.copyWith(fontWeight: FontWeight.w800),
        ),
        const SizedBox(height: 12),
        if (nothingRead)
          Text('Tap Retake and fit the whole ingredients list in the frame, flat and in good light.',
              style: t.bodyMedium!.copyWith(color: context.muted))
        else ...[
          for (final (f, hits) in alerts) AlertBanner(list: f, items: hits),
          Text('On Your Lists', style: t.titleMedium!.copyWith(fontWeight: FontWeight.w800)),
          const SizedBox(height: 4),
          if (onLists.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 6),
              child: Text('None of these ingredients are on your lists.', style: TextStyle(color: context.muted)),
            ),
          for (final (f, ms) in onLists) _ListGroup(list: f, items: ms),
          if (others.isNotEmpty)
            Theme(
              data: Theme.of(context).copyWith(dividerColor: Colors.transparent),
              child: ExpansionTile(
                tilePadding: EdgeInsets.zero,
                childrenPadding: const EdgeInsets.only(bottom: 8),
                title: Row(children: [
                  Text('${IngredientFilters.unlistedName} (${others.length})',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  const SizedBox(width: 6),
                  Icon(Icons.lock_outline_rounded, size: 14, color: context.faint),
                ]),
                children: [
                  Align(
                    alignment: Alignment.centerLeft,
                    child: Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final i in others) _Chip(text: i, color: Theme.of(context).colorScheme.outline),
                    ]),
                  ),
                ],
              ),
            ),
        ],
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerRight,
          child: TextButton.icon(
            onPressed: () => Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FiltersScreen())),
            icon: const Icon(Icons.tune_rounded, size: 18),
            label: const Text('My lists'),
          ),
        ),
        // The text exactly as the phone read it, at the bottom, open (collapsible).
        RawIngredientTextCard(text: _raw),
      ],
    );
  }
}

/// The ingredients photo, large, on a dark background so the whole label shows.
/// While it's being read, a spinner sits on top. Tap to see it full screen
/// (pinch to zoom).
class _PhotoPreview extends StatelessWidget {
  final String path;
  final bool reading;
  const _PhotoPreview({required this.path, required this.reading});

  Widget _image(BoxFit fit) => kIsWeb
      ? const Center(child: Icon(Icons.image_outlined, color: Colors.white54, size: 48))
      : Image.file(File(path.replaceFirst('file://', '')),
          fit: fit,
          errorBuilder: (_, __, ___) =>
              const Center(child: Icon(Icons.broken_image_outlined, color: Colors.white54, size: 48)));

  void _open(BuildContext context) => Navigator.of(context).push(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(
            backgroundColor: Colors.black,
            foregroundColor: Colors.white,
            title: const Text('Ingredients Photo'),
          ),
          body: InteractiveViewer(maxScale: 5, child: Center(child: _image(BoxFit.contain))),
        ),
      ));

  @override
  Widget build(BuildContext context) {
    final h = (MediaQuery.of(context).size.height * 0.36).clamp(200.0, 360.0);
    return GestureDetector(
      onTap: () => _open(context),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(16),
        child: Container(
          height: h,
          color: Colors.black,
          child: Stack(fit: StackFit.expand, children: [
            _image(BoxFit.contain),
            if (reading)
              Container(
                color: Colors.black.withValues(alpha: 0.45),
                child: const Column(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
                  CircularProgressIndicator(color: Colors.white),
                  SizedBox(height: 14),
                  Text('Reading the ingredients…',
                      style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700, fontSize: 16)),
                ]),
              )
            else
              Positioned(
                right: 8,
                bottom: 8,
                child: Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: Colors.black.withValues(alpha: 0.55),
                    borderRadius: BorderRadius.circular(20),
                  ),
                  child: const Row(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.zoom_in_rounded, color: Colors.white, size: 16),
                    SizedBox(width: 4),
                    Text('Tap to zoom', style: TextStyle(color: Colors.white, fontSize: 12)),
                  ]),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

class _ListGroup extends StatelessWidget {
  final IngredientFilter list;
  final List<IngredientMatch> items;
  const _ListGroup({required this.list, required this.items});

  @override
  Widget build(BuildContext context) {
    final c = Color(list.color);
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 6),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          Container(width: 10, height: 10, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
          const SizedBox(width: 8),
          Text('${list.name} (${items.length})', style: TextStyle(fontWeight: FontWeight.w700, color: c)),
        ]),
        const SizedBox(height: 6),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final m in items)
            _Chip(text: m.text, color: c, bold: true, onTap: () => showIngredientMatchInfo(context, m)),
        ]),
      ]),
    );
  }
}

class _Chip extends StatelessWidget {
  final String text;
  final Color color;
  final bool bold;
  final VoidCallback? onTap;
  const _Chip({required this.text, required this.color, this.bold = false, this.onTap});

  @override
  Widget build(BuildContext context) => InkWell(
        borderRadius: BorderRadius.circular(10),
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: color.withValues(alpha: bold ? 0.18 : 0.08),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(color: color.withValues(alpha: bold ? 0.7 : 0.35)),
          ),
          child: Text(text, style: TextStyle(fontSize: 13, fontWeight: bold ? FontWeight.w700 : FontWeight.w400)),
        ),
      );
}
