import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:vibration/vibration.dart';
import 'package:url_launcher/url_launcher.dart';

import '../config.dart';
import '../models/product.dart';
import '../services/product_submission.dart';
import '../services/additives.dart';
import '../services/app_state.dart';
import '../services/catalog.dart';
import '../services/ingredient_filters.dart';
import '../services/label_reader.dart';
import '../services/ocr.dart';
import '../services/price_lookup.dart';
import '../services/off_api.dart';
import '../services/scoring.dart';
import '../widgets/score_badge.dart';
import 'filters_screen.dart';
import 'label_camera_screen.dart';
import '../theme.dart';
import 'dart:io';
import 'package:flutter/foundation.dart' show kIsWeb;
import '../widgets/raw_text_card.dart';
import '../services/bug_report.dart';

class ResultScreen extends StatefulWidget {
  final String barcode;

  /// Opened from Food Explorer rather than scanned: reads our saved copy first,
  /// does not add to history or count a scan, and shows an "Add to my history" button.
  final bool browse;

  /// A product read from photos of its label (no barcode): shown as is,
  /// not looked up, not saved to the catalogue or history.
  final Product? product;
  /// The photo flow already buzzed for Alert lists on the Enter Product Name step: don't buzz again.
  final bool alertBuzzed;
  /// Photo flow: the ingredients photo's text exactly as the phone read it (Raw Ingredient Text link).
  final String? rawIngredientsText;
  /// Photo flow: show an inline "Product name (optional)" field in the header card
  /// instead of the title; the name is saved to the submission [submissionRef].
  final bool askName;
  final String? submissionRef;
  final Future<void>? submissionSaved;
  const ResultScreen({
    super.key,
    required this.barcode,
    this.browse = false,
    this.product,
    this.alertBuzzed = false,
    this.rawIngredientsText,
    this.askName = false,
    this.submissionRef,
    this.submissionSaved,
  });

  bool get fromPhoto => product != null;

  @override
  State<ResultScreen> createState() => _ResultScreenState();
}

class _ResultScreenState extends State<ResultScreen> {
  Product? _product;
  /// Photo flow: the product name typed in the header card.
  final _nameCtl = TextEditingController();
  String _savedName = '';
  HealthScore? _score;
  List<(Product, int)> _alts = [];
  bool _altsLoading = true;
  bool _loading = true;
  bool _notFound = false;
  String? _error;
  bool _readingPhoto = false;
  /// Ingredients photo taken on this page (product with no ingredient list): shown in
  /// the Ingredients card with the text read, to check and then use (no pop-up).
  String? _photoPath;
  String _photoRaw = '';
  String _photoContains = '';
  bool _photoReview = false;
  final _photoText = TextEditingController();
  PriceEstimate? _price;
  bool _priceLoading = true;
  KrogerPrice? _kroger;
  bool _krogerLoading = true;
  StorePrices? _stores; // Google Shopping prices (SerpApi), saved or searched
  bool _storesLoading = false;
  StorePrices? _savvy; // ShopSavvy prices (by barcode), saved or looked up
  bool _savvyLoading = false;
  bool _savvyOpen = true;
  bool _savvyAll = false;
  bool _storesOpen = true; // chevron on the card hides / shows the list
  bool _storesAll = false; // first 3 results, or all of them
  bool _perServing = true; // nutrition facts: per serving (default) or per 100 g/ml
  final Set<String> _closedAlerts = {}; // alert banners closed with X (until the page is opened again)
  /// Review status of the product's ingredients (null until checked / offline).
  Map<String, String>? _review;

  String _code(Product p) => p.code.isEmpty ? widget.barcode : p.code;

  /// Bumped on every setState so the open Compare Other Stores sheet (a separate route)
  /// rebuilds too, e.g. when the Google Shopping (SerpApi) results arrive.
  final ValueNotifier<int> _sheetTick = ValueNotifier(0);

  @override
  void setState(VoidCallback fn) {
    super.setState(fn);
    _sheetTick.value++;
  }

  @override
  void dispose() {
    _sheetTick.dispose();
    _photoText.dispose();
    _nameCtl.dispose();
    super.dispose();
  }

  /// Photo flow: the typed name becomes the product's name on this page and is
  /// saved to the submission (once, when it changes). Empty keeps "Photographed product".
  void _saveName() {
    final name = _nameCtl.text.trim();
    if (name == _savedName) return;
    _savedName = name;
    final ref = widget.submissionRef;
    if (ref != null) ProductSubmission.setName(ref, widget.submissionSaved ?? Future.value(), name);
    final p = _product;
    if (p != null && mounted) {
      setState(() => _product = Product(
            code: p.code,
            name: name.isEmpty ? 'Photographed product' : name,
            brand: p.brand,
            imageUrl: p.imageUrl,
            quantity: p.quantity,
            servingSize: p.servingSize,
            servingQuantity: p.servingQuantity,
            ingredientsText: p.ingredientsText,
            nutriments: p.nutriments,
            additives: p.additives,
            labels: p.labels,
            categories: p.categories,
            allergens: p.allergens,
            analysis: p.analysis,
            raw: {...p.raw, 'product_name': name},
          ));
    }
  }

  /// The ingredients photo the user took and the text read from it, inside the
  /// Ingredients card. While checking: the text can be fixed, then **Use these
  /// ingredients** (or **Retake**). After that the photo stays, with the raw text.
  Widget _photoIngredients() {
    final t = Theme.of(context).textTheme;
    final path = _photoPath!;
    final photo = GestureDetector(
      onTap: () => Navigator.of(context).push(MaterialPageRoute(
        fullscreenDialog: true,
        builder: (_) => Scaffold(
          backgroundColor: Colors.black,
          appBar: AppBar(backgroundColor: Colors.black, title: const Text('Ingredients Photo')),
          body: InteractiveViewer(maxScale: 5, child: Center(child: labelPhoto(path, BoxFit.contain))),
        ),
      )),
      child: ClipRRect(
        borderRadius: BorderRadius.circular(12),
        child: Container(
          height: _photoReview ? 200 : 140,
          color: Colors.black,
          child: Stack(fit: StackFit.expand, children: [
            labelPhoto(path, BoxFit.contain),
            Positioned(
              right: 8,
              bottom: 8,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                decoration: BoxDecoration(color: Colors.black54, borderRadius: BorderRadius.circular(20)),
                child: const Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(Icons.zoom_in_rounded, color: Colors.white, size: 15),
                  SizedBox(width: 4),
                  Text('Tap to zoom', style: TextStyle(color: Colors.white, fontSize: 11.5)),
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
    if (!_photoReview) {
      return Padding(
        padding: const EdgeInsets.only(bottom: 10),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text('From your photo', style: t.labelLarge!.copyWith(color: context.muted)),
          const SizedBox(height: 6),
          photo,
          RawIngredientTextCard(text: _photoRaw, maxHeight: 180),
          const SizedBox(height: 6),
        ]),
      );
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Your photo', style: t.labelLarge!.copyWith(color: context.muted)),
      const SizedBox(height: 6),
      photo,
      const SizedBox(height: 14),
      Text('Ingredients read', style: t.titleSmall!.copyWith(fontWeight: FontWeight.w800)),
      const SizedBox(height: 6),
      TextField(
        controller: _photoText,
        minLines: 3,
        maxLines: 10,
        style: const TextStyle(fontSize: 14, height: 1.4),
        decoration: InputDecoration(
          hintText: 'No ingredients could be read. Type them or retake the photo.',
          helperText: _photoContains.isEmpty ? 'Fix any mistakes.' : 'Fix any mistakes. Contains: $_photoContains',
          helperMaxLines: 2,
        ),
      ),
      const SizedBox(height: 10),
      Row(children: [
        Expanded(
          child: OutlinedButton.icon(
            onPressed: _readingPhoto ? null : _ingredientsFromPhoto,
            icon: const Icon(Icons.replay_rounded),
            label: const Text('Retake'),
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: ListenableBuilder(
            listenable: _photoText,
            builder: (_, __) => FilledButton.icon(
              onPressed: _photoText.text.trim().isEmpty ? null : _usePhotoIngredients,
              icon: const Icon(Icons.check_rounded),
              label: const Text('Use these'),
            ),
          ),
        ),
      ]),
      const SizedBox(height: 4),
      RawIngredientTextCard(text: _photoRaw, maxHeight: 180),
      const SizedBox(height: 8),
    ]);
  }

  /// The product name in the header card (photo flow): the full name, or
  /// *Enter product name* (wraps, never cut off). Tap it to open the name sheet.
  Widget _nameField(TextTheme t) {
    final name = _nameCtl.text.trim();
    final primary = Theme.of(context).colorScheme.primary;
    return InkWell(
      borderRadius: BorderRadius.circular(8),
      onTap: _askName,
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 2),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text.rich(
            TextSpan(children: [
              TextSpan(text: name.isEmpty ? 'Enter product name' : name),
              WidgetSpan(
                alignment: PlaceholderAlignment.middle,
                child: Padding(
                  padding: const EdgeInsets.only(left: 6),
                  child: Icon(Icons.edit_rounded, size: 17, color: name.isEmpty ? primary : context.fainter),
                ),
              ),
            ]),
            softWrap: true,
            style: t.titleMedium!.copyWith(
              fontWeight: FontWeight.w800,
              color: name.isEmpty ? primary : null,
            ),
          ),
          if (name.isEmpty)
            Text('Optional · tap to name it', style: TextStyle(color: context.faint, fontSize: 12)),
        ]),
      ),
    );
  }

  /// Bottom sheet (like Compare Other Stores) asking for the product's name:
  /// a name box with **Cancel** and **Confirm**. Confirm uses and saves the name.
  Future<void> _askName() async {
    final ctl = TextEditingController(text: _nameCtl.text);
    final name = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (ctx) => Padding(
        padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('Product Name', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
              const SizedBox(height: 4),
              Text('Enter the name of this product, as on the package.', style: TextStyle(color: ctx.muted)),
              const SizedBox(height: 14),
              TextField(
                controller: ctl,
                autofocus: true,
                maxLength: 200,
                textCapitalization: TextCapitalization.words,
                textInputAction: TextInputAction.done,
                decoration: const InputDecoration(
                  hintText: 'e.g. Chocolate Chip Granola Bar',
                  prefixIcon: Icon(Icons.local_offer_outlined),
                  counterText: '',
                ),
                onSubmitted: (v) => Navigator.of(ctx).pop(v.trim()),
              ),
              const SizedBox(height: 16),
              Row(children: [
                Expanded(
                  child: OutlinedButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Cancel')),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: ListenableBuilder(
                    listenable: ctl,
                    builder: (_, __) => FilledButton(
                      onPressed: ctl.text.trim().isEmpty ? null : () => Navigator.of(ctx).pop(ctl.text.trim()),
                      child: const Text('Confirm'),
                    ),
                  ),
                ),
              ]),
            ]),
          ),
        ),
      ),
    );
    WidgetsBinding.instance.addPostFrameCallback((_) => ctl.dispose());
    if (name == null || name.isEmpty || !mounted) return;
    _nameCtl.text = name;
    _saveName();
  }

  /// Store prices across shops. [search] spends one free SerpApi search when nothing is saved;
  /// without it only saved results (free) are shown.
  Future<void> _lookupStores(Product p, {bool search = false, bool refresh = false}) async {
    if (!mounted) return;
    setState(() => _storesLoading = true);
    final r = await PriceLookup.stores(
      barcode: _code(p),
      name: p.name,
      brand: p.brand,
      quantity: p.quantity,
      cacheOnly: !search,
      refresh: refresh,
    );
    if (!mounted) return;
    setState(() {
      _stores = r;
      _storesLoading = false;
    });
    if (search && r.status != 'ok') {
      final msg = switch (r.status) {
        'not_configured' => 'Store prices aren\'t set up yet (SerpApi key missing).',
        'quota' => 'This month\'s free store-price searches are used up.',
        _ => 'Could not get store prices. Try again later.',
      };
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  /// ShopSavvy prices by barcode. [search] spends one lookup when nothing is saved;
  /// without it only saved results (free) are shown.
  Future<void> _lookupSavvy(Product p, {bool search = false, bool refresh = false}) async {
    if (!mounted) return;
    setState(() => _savvyLoading = true);
    final r = await PriceLookup.shopSavvy(barcode: _code(p), cacheOnly: !search, refresh: refresh);
    if (!mounted) return;
    setState(() {
      _savvy = r;
      _savvyLoading = false;
    });
    if (search && r.status != 'ok') {
      final msg = switch (r.status) {
        'not_configured' => 'ShopSavvy prices aren\'t set up yet (API key missing or not accepted).',
        'quota' => 'This month\'s ShopSavvy lookups are used up.',
        _ => 'Could not get ShopSavvy prices. Try again later.',
      };
      ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(msg)));
    }
  }

  /// Kroger shelf price (needs the kroger-price Supabase function and its keys).
  void _lookupKroger(Product p) {
    if (!mounted) return;
    setState(() => _krogerLoading = true);
    PriceLookup.kroger(barcode: p.code.isEmpty ? widget.barcode : p.code, name: p.name, brand: p.brand).then((k) {
      if (mounted) {
        setState(() {
          _kroger = k;
          _krogerLoading = false;
        });
      }
    });
  }

  /// A scanned product with no ingredient list: photograph the ingredients,
  /// check the text, then rescore. Saved to the catalogue so the next scan has it.
  Future<void> _ingredientsFromPhoto() async {
    final p = _product;
    if (p == null) return;
    final photos = await Navigator.of(context).push<LabelPhotos>(
        MaterialPageRoute(builder: (_) => const LabelCameraScreen(ingredientsOnly: true)));
    final path = photos?.ingredients;
    if (path == null || !mounted) return;
    setState(() => _readingPhoto = true);
    String raw;
    try {
      raw = await Ocr.read(path);
    } catch (e) {
      if (mounted) {
        setState(() => _readingPhoto = false);
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not read the photo: $e')));
      }
      return;
    }
    if (!mounted) return;
    // The text read goes into the Ingredients card (with the photo) to check, no pop-up.
    _photoText.text = LabelReader.extractIngredients(raw);
    setState(() {
      _readingPhoto = false;
      _photoPath = path;
      _photoRaw = raw;
      _photoContains = LabelReader.extractContains(raw);
      _photoReview = true;
    });
  }

  /// "Use these ingredients" in the Ingredients card: rescore with the checked text.
  void _usePhotoIngredients() {
    final p = _product;
    final text = _photoText.text.trim();
    if (p == null || text.isEmpty) return;
    final contains = _photoContains;
    FocusScope.of(context).unfocus();
    final withContains = contains.isEmpty ? text : '$text. Contains: $contains';
    final raw2 = <String, dynamic>{
      ...p.raw,
      'code': p.code.isEmpty ? widget.barcode : p.code,
      'ingredients_text': text,
      'ingredients_text_en': text,
      'ingredients_source': 'photo',
      if (contains.isNotEmpty) 'allergens_from_label': contains,
      'additives_tags': {...p.additives, ...LabelReader.additiveTags(text)}.toList(),
      'allergens_tags': {...p.allergens, ...LabelReader.allergenTags(withContains)}.toList(),
      if (p.analysis.isEmpty) 'ingredients_analysis_tags': LabelReader.analysisTags(withContains),
    };
    final updated = Product.fromOff(raw2);
    setState(() {
      _photoReview = false;
      _product = updated;
      _score = scoreProduct(updated, prefs: AppState.I.prefs, additiveLevels: AppState.I.additiveLevels);
    });
    AppState.I.recordProduct(updated, scoreProduct(updated).score);
  }

  @override
  void initState() {
    super.initState();
    _load();
  }

  /// Which of the product's ingredients are new (waiting for review) or
  /// cancelled by an admin. Waits a moment so the scan has saved the product's
  /// ingredients first.
  Future<void> _checkIngredients(Product p) async {
    await Future.delayed(const Duration(milliseconds: 1500));
    final r = await CatalogApi.ingredientReview(p.listItems);
    if (mounted && r != null && identical(_product, p)) setState(() => _review = r);
  }

  Future<void> _load() async {
    setState(() {
      _loading = true;
      _error = null;
      _notFound = false;
    });
    try {
      // Our own table first; Open Food Facts only when we don't have the product.
      // A saved product over 30 days old may be out of date, so it is fetched fresh
      // from Open Food Facts and shown, and the same row is updated in the background.
      // If Open Food Facts can't be reached, the saved copy is shown instead.
      final saved = (widget.product == null && !widget.fromPhoto)
          ? await CatalogApi.saved(widget.barcode)
          : null;
      // User-submitted products with a real barcode are checked the same way, in case
      // Open Food Facts has added them since: if it has, its data is shown and saved
      // (the product becomes an Open Food Facts one); if not, the saved copy is shown
      // and the check waits another 30 days. Products with no barcode ('sub-' codes)
      // are never checked.
      Product? fresh;
      if (saved != null &&
          !widget.barcode.startsWith('sub-') &&
          CatalogApi.isStale(saved.lastFetched)) {
        var checked = false;
        try {
          fresh = await OffApi.fetch(widget.barcode);
          checked = true;
        } catch (_) {}
        if (fresh != null) {
          AppState.I.refreshProduct(fresh, widget.barcode);
        } else if (checked && saved.userSubmitted) {
          AppState.I.markProductChecked(widget.barcode);
        }
      }
      final p = widget.product ?? fresh ?? saved?.product ?? await OffApi.fetch(widget.barcode);
      if (!mounted) return;
      if (p == null) {
        setState(() {
          _notFound = true;
          _loading = false;
        });
        // A scanned barcode we don't have: open the camera straight away to add it
        // (same photo flow as No barcode). The Add this product button stays here.
        if (!widget.browse && widget.barcode.isNotEmpty) {
          WidgetsBinding.instance.addPostFrameCallback((_) {
            if (mounted) openLabelScan(context, barcode: widget.barcode);
          });
        }
        return;
      }
      // The shared catalogue gets the app's own score; the user sees theirs
      // (with their own additive levels).
      final sc = scoreProduct(p, prefs: AppState.I.prefs, additiveLevels: AppState.I.additiveLevels);
      final shared = scoreProduct(p);
      setState(() {
        _product = p;
        _score = sc;
        _loading = false;
      });
      _checkIngredients(p);
      // A clear double buzz when the product has something from an Alert list.
      if (!widget.alertBuzzed && IngredientFilters.alertsFor(p.listItems, AppState.I.filters).isNotEmpty) {
        alertVibrate();
      }
      if (!widget.browse && !widget.fromPhoto) {
        if (saved != null) {
          AppState.I.recordProductHit(p.code.isEmpty ? widget.barcode : p.code);
        } else {
          AppState.I.recordProduct(p, shared.score);
        }
        AppState.I.addScan(ScanEntry(
          barcode: p.code.isEmpty ? widget.barcode : p.code,
          productName: p.name,
          brand: p.brand,
          imageUrl: p.imageUrl,
          score: sc.score,
          scannedAt: DateTime.now(),
        ));
      }
      if (widget.fromPhoto) {
        setState(() {
          _altsLoading = false;
          _priceLoading = false;
          _krogerLoading = false;
        });
        return;
      }
      _lookupKroger(p);
      // Google Shopping and ShopSavvy prices load only when Compare Other Stores is opened.
      setState(() => _priceLoading = false);
      final alts = await OffApi.alternatives(p, sc.score).catchError((_) => <(Product, int)>[]);
      if (mounted) {
        setState(() {
          _alts = alts;
          _altsLoading = false;
        });
      }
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
    final canAdd = widget.browse && _product != null && _score != null;
    return Scaffold(
      appBar: AppBar(
          title: Text(widget.fromPhoto ? 'From Your Photos' : widget.browse ? 'Food Details' : 'Result'),
          actions: [
            // Favourite (heart): saves the product to the user's Favourites.
            if (_product != null && _score != null && !widget.fromPhoto)
              ListenableBuilder(
                listenable: AppState.I,
                builder: (context, _) {
                  final code = _code(_product!);
                  final fav = AppState.I.isFavorite(code);
                  return IconButton(
                    tooltip: fav ? 'Remove from Favourites' : 'Add to Favourites',
                    icon: Icon(fav ? Icons.favorite_rounded : Icons.favorite_border_rounded,
                        color: fav ? const Color(0xFFE0453A) : null),
                    onPressed: () async {
                      final p = _product!;
                      final now = await AppState.I.toggleFavorite(ScanEntry(
                        barcode: code,
                        productName: p.name.isEmpty ? 'Unnamed product' : p.name,
                        brand: p.brand,
                        imageUrl: p.imageUrl,
                        score: _score!.score,
                        scannedAt: DateTime.now(),
                      ));
                      if (!context.mounted) return;
                      ScaffoldMessenger.of(context)
                        ..hideCurrentSnackBar()
                        ..showSnackBar(SnackBar(
                            content: Text(now ? 'Added to Favourites.' : 'Removed from Favourites.')));
                    },
                  );
                },
              ),
            ReportBugButton(
              screen: widget.fromPhoto ? 'Product from photos' : 'Product page',
              details: () => {
                'barcode': _product?.code.isNotEmpty == true ? _product!.code : widget.barcode,
                if (_product != null) 'product_name': _product!.name,
                if (_score != null) 'score': _score!.score,
                if (widget.fromPhoto) 'ingredients_text': _product?.raw['ingredients_text'],
                if ((widget.rawIngredientsText ?? '').isNotEmpty) 'raw_ingredients_text': widget.rawIngredientsText,
              },
            ),
          ]),
      floatingActionButton: canAdd
          ? ListenableBuilder(
              listenable: AppState.I,
              builder: (context, _) {
                final added = AppState.I.inHistory(_product!.code.isEmpty ? widget.barcode : _product!.code);
                return FloatingActionButton.extended(
                  onPressed: added ? null : _addToHistory,
                  backgroundColor: added ? context.card : null,
                  icon: Icon(added ? Icons.check_rounded : Icons.add_rounded),
                  label: Text(added ? 'In your history' : 'Add to my history'),
                );
              },
            )
          : null,
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : _notFound
              ? _message(Icons.search_off_rounded, 'Product not found',
                  'Barcode ${widget.barcode} is not in our database yet. Add it with a few photos '
                      'and we\'ll check it and add it for everyone.',
                  action: ('Add this product', () => openLabelScan(context, barcode: widget.barcode)))
              : _error != null
                  ? _message(Icons.wifi_off_rounded, 'Something went wrong', _error!, retry: true)
                  : ListenableBuilder(listenable: AppState.I, builder: (context, _) => _body(context)),
    );
  }

  Future<void> _addToHistory() async {
    final p = _product!;
    await AppState.I.addToHistory(
      barcode: p.code.isEmpty ? widget.barcode : p.code,
      name: p.name,
      brand: p.brand,
      imageUrl: p.imageUrl,
      score: scoreProduct(p, prefs: AppState.I.prefs, additiveLevels: AppState.I.additiveLevels).score,
    );
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(SnackBar(
      content: Text(AppState.I.signedIn ? 'Added to your history' : 'Added to your history on this phone'),
    ));
  }

  /// Suggestions (to watch) then positives, as compact lines. All of them are shown
  /// (Dec 2026: no Show more button).
  List<Widget> _tipLines(HealthScore s) {
    final tips = [
      for (final x in s.suggestions) (Icons.tips_and_updates_outlined, const Color(0xFFE07B00), x),
      for (final x in s.positives) (Icons.check_circle_outline_rounded, const Color(0xFF1E9E4A), x),
    ];
    if (tips.isEmpty) return const [];
    return [
      const SizedBox(height: 8),
      for (final (icon, color, text) in tips)
        Padding(
          padding: const EdgeInsets.symmetric(vertical: 2),
          child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Icon(icon, color: color, size: 16),
            const SizedBox(width: 8),
            Expanded(child: Text(text, style: const TextStyle(fontSize: 13, height: 1.3))),
          ]),
        ),
    ];
  }

  /// Kroger's shelf price near the user (when found), links that open Google Shopping,
  /// Walmart and Amazon, and a Compare Other Stores button (Kroger, Instacart, Target, ZIP code).
  Widget _priceBody(Product p) {
    final k = _kroger;
    final links = PriceLookup.links(name: p.name, brand: p.brand, barcode: _code(p));
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        const Icon(Icons.sell_outlined, color: Color(0xFF1E9E4A)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            const Text('Price', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            if (_krogerLoading)
              Text('Checking Kroger…', style: TextStyle(color: context.muted, fontSize: 13)),
            if (k != null) ..._krogerLines(k),
          ]),
        ),
      ]),
      const SizedBox(height: 4),
      for (final l in links.take(PriceLookup.mainStoreCount))
        ListTile(
          contentPadding: EdgeInsets.zero,
          dense: true,
          visualDensity: VisualDensity.compact,
          leading: const Icon(Icons.storefront_outlined),
          title: Text(l.shop),
          trailing: const Icon(Icons.open_in_new_rounded, size: 18),
          onTap: () => _openStore(l.url),
        ),
      const SizedBox(height: 4),
      SizedBox(
        width: double.infinity,
        child: FilledButton(onPressed: () => _comparePrices(p), child: const Text('Compare Other Stores')),
      ),
    ]);
  }

  Future<void> _openStore(Uri url) async {
    final ok = await launchUrl(url, mode: LaunchMode.externalApplication).catchError((_) => false);
    if (!ok && mounted) {
      ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open the store page.')));
    }
  }

  /// Prices at many stores from Google Shopping (SerpApi free plan), best match first, then cheapest.
  /// Every result is listed; ones whose size looks different are marked.
  Widget _storesBody(Product p) => _offersSection(
        title: 'Prices at Other Stores',
        icon: Icons.storefront_outlined,
        result: _stores,
        loading: _storesLoading,
        open: _storesOpen,
        all: _storesAll,
        onToggleOpen: () => setState(() => _storesOpen = !_storesOpen),
        onToggleAll: () => setState(() => _storesAll = !_storesAll),
        onSearch: ({bool refresh = false}) => _lookupStores(p, search: true, refresh: refresh),
        prompt: 'Search Google Shopping for this product\'s price at many stores.',
        empty: 'No store prices found for "${_stores?.query ?? ''}".',
        order: 'best match first',
        footnote: 'From Google Shopping, mostly online prices. Searched by name, so check the size.',
      );

  /// Prices from ShopSavvy, looked up by barcode (exact product), cheapest first.
  Widget _savvyBody(Product p) => _offersSection(
        title: 'Prices from ShopSavvy',
        icon: Icons.qr_code_2_rounded,
        result: _savvy,
        loading: _savvyLoading,
        open: _savvyOpen,
        all: _savvyAll,
        onToggleOpen: () => setState(() => _savvyOpen = !_savvyOpen),
        onToggleAll: () => setState(() => _savvyAll = !_savvyAll),
        onSearch: ({bool refresh = false}) => _lookupSavvy(p, search: true, refresh: refresh),
        prompt: 'Look up this barcode on ShopSavvy for prices at many stores.',
        empty: 'ShopSavvy has no prices for this barcode.',
        order: 'cheapest first',
        footnote: 'From ShopSavvy, matched by barcode.',
      );

  /// One price-results section (Google Shopping or ShopSavvy): title with Search /
  /// refresh / show-hide, the first 3 offers with Show all, and a source note.
  Widget _offersSection({
    required String title,
    required IconData icon,
    required StorePrices? result,
    required bool loading,
    required bool open,
    required bool all,
    required VoidCallback onToggleOpen,
    required VoidCallback onToggleAll,
    required void Function({bool refresh}) onSearch,
    required String prompt,
    required String empty,
    required String order,
    required String footnote,
  }) {
    final r = result;
    final offers = r?.offers ?? const <StoreOffer>[];
    final hasResults = r != null && r.status == 'ok';
    String sub;
    if (loading) {
      sub = 'Searching stores…';
    } else if (!hasResults) {
      sub = prompt;
    } else if (offers.isEmpty) {
      sub = empty;
    } else {
      final d = r.fetchedAt;
      sub = '${offers.length} result${offers.length == 1 ? '' : 's'}, $order'
          '${d == null ? '' : ' · checked ${d.month}/${d.day}'}';
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Row(children: [
        Icon(icon, color: const Color(0xFF1E9E4A)),
        const SizedBox(width: 12),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
            Text(sub, style: TextStyle(color: context.muted, fontSize: 13)),
          ]),
        ),
        const SizedBox(width: 8),
        if (loading)
          const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2))
        else if (!hasResults)
          FilledButton.tonal(onPressed: () => onSearch(), child: const Text('Search'))
        else ...[
          IconButton(
            tooltip: 'Search again',
            icon: const Icon(Icons.refresh_rounded),
            onPressed: () => onSearch(refresh: true),
          ),
          if (offers.isNotEmpty)
            IconButton(
              tooltip: open ? 'Hide results' : 'Show results',
              icon: Icon(open ? Icons.expand_less_rounded : Icons.expand_more_rounded),
              onPressed: onToggleOpen,
            ),
        ],
      ]),
      if (open) ...[
        for (final o in (all ? offers : offers.take(3))) _offerTile(o),
        if (offers.length > 3)
          Center(
            child: TextButton.icon(
              onPressed: onToggleAll,
              icon: Icon(all ? Icons.expand_less_rounded : Icons.expand_more_rounded),
              label: Text(all ? 'Show less' : 'Show all ${offers.length} results'),
            ),
          ),
      ],
      if (open && hasResults && offers.isNotEmpty)
        Padding(
          padding: const EdgeInsets.only(top: 6),
          child: Text(footnote, style: TextStyle(color: context.faint, fontSize: 11)),
        ),
    ]);
  }

  /// One Prices card: the price estimate (shopper reports, Kroger) on top, then prices at other stores.
  Widget _pricesCard(Product p) => Padding(
        padding: const EdgeInsets.only(top: 14),
        child: _Card(
          // Price + store links + Compare Other Stores. Google Shopping (SerpApi) and
          // ShopSavvy prices are inside Compare Other Stores (Dec 2026).
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            _priceBody(p),
          ]),
        ),
      );

  Widget _offerTile(StoreOffer o) {
    final notes = [
      if (o.oldPriceText != null) 'was ${o.oldPriceText}',
      if (o.sizeMatch == false) 'different size?',
      if (o.delivery != null) o.delivery!,
    ];
    return InkWell(
      onTap: o.link.isEmpty
          ? null
          : () async {
              final ok = await launchUrl(Uri.parse(o.link), mode: LaunchMode.externalApplication)
                  .catchError((_) => false);
              if (!ok && mounted) {
                ScaffoldMessenger.of(context)
                    .showSnackBar(const SnackBar(content: Text('Could not open the store page.')));
              }
            },
      child: Padding(
        padding: const EdgeInsets.symmetric(vertical: 8),
        child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
          SizedBox(
            width: 64,
            child: Text(o.priceText,
                style: TextStyle(
                    fontWeight: FontWeight.w800,
                    fontSize: 15,
                    color: o.sizeMatch == false ? context.faint : context.strong)),
          ),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(o.store, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
              Text(o.title, maxLines: 2, overflow: TextOverflow.ellipsis,
                  style: TextStyle(color: context.muted, fontSize: 12)),
              if (notes.isNotEmpty)
                Text(notes.join(' · '),
                    style: TextStyle(
                        color: o.sizeMatch == false ? const Color(0xFFD9822B) : context.faint, fontSize: 12)),
            ]),
          ),
          if (o.link.isNotEmpty) Icon(Icons.open_in_new_rounded, size: 16, color: context.fainter),
        ]),
      ),
    );
  }

  List<Widget> _krogerLines(KrogerPrice k) {
    final price = k.promoText != null ? '${k.promoText} on sale (was ${k.priceText})' : k.priceText;
    final notes = [
      k.storeText,
      if (!k.nearby) 'no Kroger store near you, reference price',
      if (!k.exact && k.description.isNotEmpty) 'closest match: ${k.description}',
    ];
    return [
      Padding(
        padding: const EdgeInsets.only(top: 6),
        child: Text('Kroger: $price${k.size.isNotEmpty ? ' · ${k.size}' : ''}',
            style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 14)),
      ),
      Text(notes.where((s) => s.isNotEmpty).join(' · '), style: TextStyle(color: context.muted, fontSize: 12)),
    ];
  }

  /// Asks for the ZIP code used to pick the nearest Kroger-family store.
  Future<void> _changeZip(Product p) async {
    final ctrl = TextEditingController(text: await PriceLookup.zip());
    if (!mounted) return;
    final zip = await showDialog<String>(
      context: context,
      builder: (context) => AlertDialog(
        title: const Text('Your ZIP code'),
        content: TextField(
          controller: ctrl,
          autofocus: true,
          keyboardType: TextInputType.number,
          maxLength: 5,
          decoration: const InputDecoration(hintText: 'e.g. 08844', helperText: 'Used to find the nearest Kroger-family store.'),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.pop(context), child: const Text('Cancel')),
          FilledButton(onPressed: () => Navigator.pop(context, ctrl.text.trim()), child: const Text('Save')),
        ],
      ),
    );
    if (zip == null) return;
    if (zip.isNotEmpty && !RegExp(r'^\d{5}$').hasMatch(zip)) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('A ZIP code is 5 digits.')));
      }
      return;
    }
    await PriceLookup.setZip(zip);
    if (mounted) _lookupKroger(p);
  }

  /// Compare Other Stores: every store link (Google Shopping, Walmart, Amazon, Kroger,
  /// Instacart, Target), the Kroger ZIP code, then the Google Shopping prices from SerpApi
  /// below them. Scrolls; saved SerpApi results show for free, Search spends one search.
  Future<void> _comparePrices(Product p) async {
    final zip = await PriceLookup.zip();
    if (!mounted) return;
    final links = PriceLookup.links(name: p.name, brand: p.brand, barcode: _code(p));
    // Saved results only (free); a paid lookup happens only on Search / refresh.
    if (_stores == null && !_storesLoading) _lookupStores(p);
    if (AppConfig.shopSavvyEnabled && _savvy == null && !_savvyLoading) _lookupSavvy(p);
    final picked = await showModalBottomSheet<Object>(
      context: context,
      showDragHandle: true,
      isScrollControlled: true,
      builder: (context) => DraggableScrollableSheet(
        expand: false,
        initialChildSize: 0.75,
        minChildSize: 0.4,
        maxChildSize: 0.95,
        builder: (context, scroll) => SafeArea(
          child: ListView(controller: scroll, children: [
            const Padding(
              padding: EdgeInsets.fromLTRB(20, 0, 20, 4),
              child: Text('Compare Other Stores', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
              child: Text('Opens the app or website.', style: TextStyle(color: context.muted)),
            ),
            ListTile(
              leading: const Icon(Icons.location_on_outlined),
              title: Text(zip.isEmpty ? 'Set Your ZIP Code for Kroger Prices' : 'Kroger Prices Near $zip'),
              subtitle: zip.isEmpty ? const Text('Without it, a reference store is used.') : null,
              trailing: const Text('Change'),
              onTap: () => Navigator.of(context).pop('zip'),
            ),
            for (final l in links)
              ListTile(
                leading: const Icon(Icons.storefront_outlined),
                title: Text(l.shop),
                trailing: const Icon(Icons.open_in_new_rounded, size: 18),
                // Opens the store with the sheet left open, so coming back to the
                // app shows this list again (it used to close the sheet first).
                onTap: () => _openStore(l.url),
              ),
            const Divider(height: 24),
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 16),
              child: ListenableBuilder(
                listenable: _sheetTick,
                builder: (context, _) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  _storesBody(p),
                  if (AppConfig.shopSavvyEnabled) ...[
                    const Divider(height: 28),
                    _savvyBody(p),
                  ],
                ]),
              ),
            ),
          ]),
        ),
      ),
    );
    if (picked == 'zip') {
      await _changeZip(p);
      // Back to the store list after setting the ZIP code.
      if (mounted) await _comparePrices(p);
    }
  }

  Widget _message(IconData icon, String title, String text,
          {bool retry = false, (String, VoidCallback)? action}) =>
      Center(
        child: Padding(
          padding: const EdgeInsets.all(32),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            Icon(icon, size: 56, color: context.fainter),
            const SizedBox(height: 12),
            Text(title, style: Theme.of(context).textTheme.titleLarge),
            const SizedBox(height: 8),
            Text(text, textAlign: TextAlign.center, style: TextStyle(color: context.muted)),
            if (retry) ...[
              const SizedBox(height: 16),
              FilledButton(onPressed: _load, child: const Text('Try again')),
            ],
            if (action != null) ...[
              const SizedBox(height: 16),
              FilledButton.icon(
                onPressed: action.$2,
                icon: const Icon(Icons.add_a_photo_outlined),
                label: Text(action.$1),
              ),
            ],
          ]),
        ),
      );

  Widget _body(BuildContext context) {
    final p = _product!;
    final s = scoreProduct(p, prefs: AppState.I.prefs, additiveLevels: AppState.I.additiveLevels);
    final t = Theme.of(context).textTheme;
    final alerts = IngredientFilters.alertsFor(p.listItems, AppState.I.filters);
    final Widget? nutritionTile = s.nutrients.isEmpty
        ? null
        : Builder(builder: (context) {
            // Per serving by default; per 100 g/ml when the product has no serving data or the user picks it.
            final hasServing = s.nutrients.any((n) => n.perServing != null);
            final serving = hasServing && _perServing;
            final per100 = p.isBeverage ? 'Per 100 ml' : 'Per 100 g';
            return _Section(title: 'Nutrition Facts', children: [
              if (hasServing)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: SegmentedButton<bool>(
                    showSelectedIcon: false,
                    segments: [
                      const ButtonSegment(value: true, label: Text('Per serving')),
                      ButtonSegment(value: false, label: Text(per100)),
                    ],
                    selected: {serving},
                    onSelectionChanged: (v) => setState(() => _perServing = v.first),
                  ),
                ),
              _NutrientHeader(
                  label: serving ? (p.servingSize != null ? 'Per serving (${p.servingSize})' : 'Per serving') : per100),
              for (final n in s.nutrients) _NutrientRow(n, serving: serving),
            ]);
          });
    final Widget ingredientsTile = _Section(title: 'Ingredients', children: [
          if (p.ingredientList.isEmpty && _photoPath == null) ...[
            Text('No ingredient list for this product yet.', style: TextStyle(color: context.muted)),
            if (!widget.fromPhoto && Ocr.available) ...[
              const SizedBox(height: 8),
              FilledButton.icon(
                onPressed: _readingPhoto ? null : _ingredientsFromPhoto,
                icon: _readingPhoto
                    ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                    : const Icon(Icons.photo_camera_outlined),
                label: const Text('Take a picture of the Ingredients'),
              ),
            ],
          ],
          if (_photoPath != null) _photoIngredients(),
          // Ingredients only; the Contains statement has its own section below.
          if (p.ingredientList.isNotEmpty)
            ListenableBuilder(
              listenable: AppState.I,
              builder: (context, _) => GroupedIngredients(p.ingredientList, review: _review),
            ),
        ]);
    // The label's "Contains:" statement (allergens), sorted into the user's lists
    // exactly like the ingredients (every item shown, unlisted ones under Unlisted).
    final contains = p.containsList;
    final Widget containsTile = _Section(title: 'Contains (${contains.length})', children: [
      if (contains.isEmpty)
        Text('No "Contains" statement for this product.', style: TextStyle(color: context.muted))
      else
        ListenableBuilder(
          listenable: AppState.I,
          builder: (context, _) => GroupedIngredients(contains, review: const {}),
        ),
    ]);
    return ListView(
      padding: const EdgeInsets.fromLTRB(16, 0, 16, 32),
      children: [
        // Alert lists (My Ingredient Rules) this product breaks, at the very top.
        for (final (f, items) in alerts)
          if (!_closedAlerts.contains(f.id))
            AlertBanner(list: f, items: items, onClose: () => setState(() => _closedAlerts.add(f.id))),
        // Header
        _Card(
          child: Column(children: [
          Row(children: [
            ProductThumb(url: p.imageUrl, size: 76),
            const SizedBox(width: 14),
            Expanded(
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                if (widget.askName) _nameField(t) else
                  Text(p.name, style: t.titleMedium!.copyWith(fontWeight: FontWeight.w800)),
                if (p.brand.isNotEmpty)
                  Text([p.brand, if (p.quantity != null) p.quantity].join(' · '),
                      style: t.bodyMedium!.copyWith(color: context.muted)),
                const SizedBox(height: 8),
                Text(s.label,
                    style: t.titleLarge!.copyWith(color: s.color, fontWeight: FontWeight.w800)),
              ]),
            ),
            ScoreRing(score: s.score, size: 84),
          ]),
          // Compact score breakdown, kept inside the product card (no separate tile).
          const SizedBox(height: 10),
          _Bar(label: 'Nutrition (60%)', value: s.nutrition),
          _Bar(label: 'Additives (30%)', value: s.additivesScore),
          _Bar(label: 'Organic (10%)', value: s.organic ? 100 : 0),
          // Short suggestions, kept inside the product card (no separate Suggestions tile).
          ..._tipLines(s),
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
                  backgroundColor: context.redTint,
                  side: BorderSide.none,
                ),
            ]),
          ),
        // Order (barcode scans and photo products alike): product card (with warnings), Nutrition facts,
        // Ingredients, Additives, Prices, then Healthier alternatives.
        if (nutritionTile != null) nutritionTile,
        ingredientsTile,
        containsTile,
        _Section(title: 'Additives (${s.additives.length})', children: [
          if (s.additives.isEmpty)
            const _Bullet(icon: Icons.check_circle_outline_rounded, color: Color(0xFF1E9E4A), text: 'No additives listed.')
          else ...[
            for (final r in Risk.values.reversed)
              if (s.additives.any((a) => a.risk == r)) ...[
                Padding(
                  padding: const EdgeInsets.only(top: 6, bottom: 2),
                  // Tap the level name to see what it means (keeps the page short: no legend).
                  child: Tooltip(
                    message: '${r.label}: ${r.meaning}',
                    triggerMode: TooltipTriggerMode.tap,
                    showDuration: const Duration(seconds: 5),
                    preferBelow: false,
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Container(
                          width: 10,
                          height: 10,
                          decoration: BoxDecoration(color: _AdditiveRow.colorFor(r), shape: BoxShape.circle)),
                      const SizedBox(width: 8),
                      Text('${r.label} (${s.additives.where((a) => a.risk == r).length})',
                          style: TextStyle(fontWeight: FontWeight.w700, color: _AdditiveRow.colorFor(r))),
                      const SizedBox(width: 4),
                      Icon(Icons.info_outline_rounded, size: 15, color: _AdditiveRow.colorFor(r)),
                    ]),
                  ),
                ),
                for (final a in s.additives.where((a) => a.risk == r)) _AdditiveRow(a),
              ],
            Padding(
              padding: EdgeInsets.only(top: 4),
              child: Text('Tap a level to see what it means. Tap an additive to set your own level.',
                  style: TextStyle(color: context.faint, fontSize: 12)),
            ),
          ],
        ]),
        if (!widget.fromPhoto) _pricesCard(p),
        if (!widget.fromPhoto)
        _Section(title: 'Healthier Alternatives', children: [
          if (_altsLoading)
            Padding(
              padding: EdgeInsets.symmetric(vertical: 6),
              child: Row(children: [
                SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
                SizedBox(width: 12),
                Text('Finding healthier options…', style: TextStyle(color: context.muted)),
              ]),
            )
          else if (_alts.isEmpty)
            Text(
                s.score >= 75
                    ? 'This is already one of the better choices in its category.'
                    : 'No healthier alternatives found for this product yet.',
                style: TextStyle(color: context.muted))
          else
            for (final (a, sc) in _alts)
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: ProductThumb(url: a.imageUrl, size: 48),
                title: Text(a.name, maxLines: 2, overflow: TextOverflow.ellipsis),
                subtitle: Text(_whyBetter(p, a), maxLines: 2, overflow: TextOverflow.ellipsis),
                trailing: ScoreChip(score: sc),
                onTap: () => Navigator.of(context).push(
                    MaterialPageRoute(builder: (_) => ResultScreen(barcode: a.code, browse: widget.browse))),
              ),
        ]),
        const SizedBox(height: 16),
        Text(
            widget.fromPhoto
                ? (s.hasNutritionData
                    ? 'Read from your photos. Text recognition can make mistakes: check it against the package.'
                    : 'Read from your photo of the ingredients. No nutrition facts, so the nutrition part of the score is neutral.')
                : 'Barcode ${p.code} · Data from Open Food Facts (openfoodfacts.org), ODbL licence.',
            textAlign: TextAlign.center, style: t.bodySmall!.copyWith(color: context.faint)),
        // Raw Ingredient Text at the bottom of the page, open by default (collapsible):
        // the photo's text as the phone read it, else the product data's ingredient text.
        if ((widget.rawIngredientsText ?? '').trim().isNotEmpty || p.ingredientsText.trim().isNotEmpty)
          RawIngredientTextCard(
            text: (widget.rawIngredientsText ?? '').trim().isNotEmpty ? widget.rawIngredientsText! : p.ingredientsText,
            subtitle: (widget.rawIngredientsText ?? '').trim().isNotEmpty
                ? 'Exactly as the phone read it'
                : 'As the product data has it',
          ),
        // Raw Contains text (testing): the statement exactly as read / as the data has it.
        RawIngredientTextCard(
          title: 'Raw Contains Text',
          text: p.containsText,
          subtitle: p.containsText.isEmpty ? 'Nothing found' : p.containsSource,
        ),
      ],
    );
  }
}

/// Short reason an alternative is healthier, e.g. "Brand · less sugar, no additives".
String _whyBetter(Product current, Product alt) {
  final reasons = <String>[];
  bool less(String key, double minDiff) {
    final c = current.per100(key), a = alt.per100(key);
    return c != null && a != null && c - a >= minDiff && a < c * 0.75;
  }
  if (less('sugars', 2)) reasons.add('less sugar');
  if (less('saturated-fat', 1)) reasons.add('less saturated fat');
  if (less('salt', 0.2)) reasons.add('less salt');
  if (current.additives.isNotEmpty && alt.additives.isEmpty) {
    reasons.add('no additives');
  } else if (alt.additives.length < current.additives.length) {
    reasons.add('fewer additives');
  }
  final cf = current.per100('fiber'), af = alt.per100('fiber');
  if (af != null && af - (cf ?? 0) >= 2) reasons.add('more fibre');
  final parts = [if (alt.brand.isNotEmpty) alt.brand, if (reasons.isNotEmpty) reasons.take(3).join(', ')];
  return parts.join(' · ');
}

/// Alert lists: buzz-pause-buzz (about 1 second) with the phone's vibration motor.
/// HapticFeedback alone is a tiny tick that many phones skip when touch vibration is off.

Future<void> alertVibrate() async {
  try {
    if (await Vibration.hasVibrator() == true) {
      await Vibration.vibrate(pattern: [0, 400, 200, 400]);
      return;
    }
  } catch (_) {}
  HapticFeedback.heavyImpact();
}

class _Card extends StatelessWidget {
  final Widget child;
  const _Card({required this.child});
  @override
  Widget build(BuildContext context) => Container(
        padding: const EdgeInsets.all(16),
        decoration: BoxDecoration(
          color: context.card,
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
      padding: const EdgeInsets.symmetric(vertical: 2),
      child: Row(children: [
        SizedBox(width: 110, child: Text(label, style: TextStyle(fontSize: 12, color: context.muted))),
        Expanded(
          child: ClipRRect(
            borderRadius: BorderRadius.circular(4),
            child: LinearProgressIndicator(
              value: value / 100,
              minHeight: 6,
              backgroundColor: c.withValues(alpha: 0.15),
              valueColor: AlwaysStoppedAnimation(c),
            ),
          ),
        ),
        SizedBox(width: 30, child: Text('$value', textAlign: TextAlign.right, style: const TextStyle(fontSize: 12))),
      ]),
    );
  }
}

class _NutrientHeader extends StatelessWidget {
  final String label; // which amounts the column shows
  const _NutrientHeader({required this.label});
  @override
  Widget build(BuildContext context) {
    final style = TextStyle(color: context.muted, fontSize: 12, fontWeight: FontWeight.w600);
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: Row(children: [
        Expanded(child: Text(label, style: style)),
        const SizedBox(width: 82),
      ]),
    );
  }
}

String _num(double v) => v >= 10 ? v.toStringAsFixed(0) : v.toStringAsFixed(1);

class _NutrientRow extends StatelessWidget {
  final NutrientLine n;
  final bool serving; // show the per-serving amount (else per 100 g/ml)
  const _NutrientRow(this.n, {this.serving = false});
  @override
  Widget build(BuildContext context) {
    final color = n.isGood
        ? const Color(0xFF1E9E4A)
        : n.level == Level.high
            ? const Color(0xFFE0453A)
            : const Color(0xFFF29A2E);
    final word = switch (n.level) { Level.low => 'Low', Level.moderate => 'Moderate', Level.high => 'High' };
    final v = serving ? n.perServing : n.value;
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(children: [
        Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        const SizedBox(width: 10),
        Expanded(child: Text(n.name)),
        SizedBox(
          width: 96,
          child: Text(v == null ? '–' : '${_num(v)} ${n.unit}',
              textAlign: TextAlign.right, style: const TextStyle(fontWeight: FontWeight.w600)),
        ),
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

  static Color colorFor(Risk r) => switch (r) {
        Risk.none => const Color(0xFF1E9E4A),
        Risk.limited => const Color(0xFF7CC242),
        Risk.moderate => const Color(0xFFF29A2E),
        Risk.high => const Color(0xFFE0453A),
      };

  @override
  Widget build(BuildContext context) {
    final color = colorFor(a.risk);
    final what = [
      if (a.purpose.isNotEmpty) a.purpose,
      a.note,
      if (a.userSet) 'App level: ${a.defaultRisk!.label}',
    ].join(' · ');
    return InkWell(
      onTap: () => showAdditiveLevelSheet(context, a),
      child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Padding(
          padding: const EdgeInsets.only(top: 5),
          child: Container(width: 10, height: 10, decoration: BoxDecoration(color: color, shape: BoxShape.circle)),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(a.title, style: const TextStyle(fontWeight: FontWeight.w700)),
            const SizedBox(height: 2),
            Text(what, style: TextStyle(color: context.muted, fontSize: 13)),
          ]),
        ),
        // The level is already the group heading above (High, Moderate...), so no label on
        // every row; only additives the user set themselves are marked.
        if (a.userSet) ...[
          const SizedBox(width: 8),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: color.withValues(alpha: 0.12),
              borderRadius: BorderRadius.circular(8),
            ),
            child: Text('Your setting', style: TextStyle(color: color, fontSize: 12, fontWeight: FontWeight.w600)),
          ),
        ],
      ]),
      ),
    );
  }
}

/// Banner for an Alert list the product breaks, at the top of the result:
/// a solid header in the list's colour ("Contains 2 from Don't buy"), then the
/// matching ingredients as chips (tap one to see what it is).
/// Banner for an Alert list the product breaks (result page and the photo flow's name step).
class AlertBanner extends StatelessWidget {
  final IngredientFilter list;
  final List<IngredientMatch> items;
  /// Null hides the close button.
  final VoidCallback? onClose;
  const AlertBanner({super.key, required this.list, required this.items, this.onClose});

  @override
  Widget build(BuildContext context) {
    final c = Color(list.color);
    // Dark text on light list colours (yellow, lime...), white on the rest.
    final onC = c.computeLuminance() > 0.5 ? Colors.black87 : Colors.white;
    final seen = <String>{};
    final unique = [for (final m in items) if (seen.add(m.text.toLowerCase())) m];
    final n = unique.length;
    return Padding(
      padding: const EdgeInsets.only(bottom: 12),
      child: Container(
        clipBehavior: Clip.antiAlias,
        decoration: BoxDecoration(
          color: Theme.of(context).colorScheme.surface,
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: c.withValues(alpha: 0.55)),
          boxShadow: [BoxShadow(color: c.withValues(alpha: 0.25), blurRadius: 14, offset: const Offset(0, 4))],
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            color: c,
            padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
            child: Row(children: [
              Container(
                width: 38,
                height: 38,
                decoration: BoxDecoration(color: onC.withValues(alpha: 0.18), shape: BoxShape.circle),
                child: Icon(Icons.warning_rounded, color: onC, size: 22),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text('Contains $n from ${list.name}',
                      style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: onC, height: 1.2)),
                  const SizedBox(height: 2),
                  Text('On your ${list.name} alert list',
                      style: TextStyle(fontSize: 12.5, color: onC.withValues(alpha: 0.85))),
                ]),
              ),
              if (onClose != null)
                IconButton(
                  tooltip: 'Close',
                  visualDensity: VisualDensity.compact,
                  icon: Icon(Icons.close_rounded, color: onC),
                  onPressed: onClose,
                ),
            ]),
          ),
          Container(
            color: c.withValues(alpha: 0.08),
            padding: const EdgeInsets.fromLTRB(12, 12, 12, 12),
            child: Wrap(spacing: 8, runSpacing: 8, children: [
              for (final m in unique)
                InkWell(
                  borderRadius: BorderRadius.circular(20),
                  onTap: () => showIngredientMatchInfo(context, m),
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
                    decoration: BoxDecoration(
                      color: c.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: c.withValues(alpha: 0.6)),
                    ),
                    child: Row(mainAxisSize: MainAxisSize.min, children: [
                      Container(width: 8, height: 8, decoration: BoxDecoration(color: c, shape: BoxShape.circle)),
                      const SizedBox(width: 6),
                      Text(m.text, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 13.5)),
                    ]),
                  ),
                ),
            ]),
          ),
        ]),
      ),
    );
  }
}

/// Ingredients sorted into the user's own lists (Non-veg, Egg, Dairy, Veg...).
/// Tap an ingredient to see what it is. An ingredient in
/// several lists shows up under each of them.
/// Ingredients sorted into the user's ingredient rule lists (also used on the
/// Enter Product Name step of the photo flow).
class GroupedIngredients extends StatelessWidget {
  final List<String> ingredients;

  /// Review status per ingredient from the database (CatalogApi.ingredientReview),
  /// or null when unknown. With it, every ingredient is shown: ones no list names
  /// and the database doesn't know yet ('pending') go under the read-only
  /// New Ingredients group; ones an admin cancelled ('rejected') are left out.
  final Map<String, String>? review;
  const GroupedIngredients(this.ingredients, {super.key, this.review});

  /// Colour of the New Ingredients group (fixed; it isn't a user list).
  static const newColor = Color(0xFF00897B);

  @override
  Widget build(BuildContext context) {
    final r = review;
    final shown = r == null ? ingredients : [for (final i in ingredients) if (r[i] != 'rejected') i];
    final all = IngredientFilters.group(shown, IngredientFilters.active(AppState.I.filters),
        showUnlisted: r != null);
    final fresh = <IngredientMatch>[];
    final groups = <(IngredientFilter, List<IngredientMatch>)>[];
    for (final (f, items) in all) {
      if (r != null && f.catchAll) {
        fresh.addAll(items.where((m) => r[m.text] == 'pending'));
        final rest = items.where((m) => r[m.text] != 'pending').toList();
        if (rest.isNotEmpty) groups.add((f, rest));
      } else {
        groups.add((f, items));
      }
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      if (fresh.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 2),
          child: Row(children: [
            const Icon(Icons.fiber_new_rounded, size: 18, color: newColor),
            const SizedBox(width: 6),
            Text('New Ingredients (${fresh.length})',
                style: const TextStyle(fontWeight: FontWeight.w700, color: newColor)),
            const SizedBox(width: 6),
            const Icon(Icons.lock_outline_rounded, size: 14, color: newColor),
          ]),
        ),
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Text('Not in our database yet; sent to our team to review. This list can\'t be edited.',
              style: TextStyle(color: context.faint, fontSize: 12)),
        ),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final m in fresh)
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => showIngredientMatchInfo(context, m),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: newColor.withValues(alpha: 0.12),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: newColor.withValues(alpha: 0.5)),
                ),
                child: Text(m.text, style: const TextStyle(fontSize: 13)),
              ),
            ),
        ]),
        const SizedBox(height: 6),
      ],
      for (final (f, items) in groups) ...[
        Padding(
          padding: const EdgeInsets.only(top: 6, bottom: 6),
          child: Row(children: [
            Container(width: 10, height: 10, decoration: BoxDecoration(color: Color(f.color), shape: BoxShape.circle)),
            const SizedBox(width: 8),
            Text('${f.name} (${items.length})',
                style: TextStyle(fontWeight: FontWeight.w700, color: Color(f.color))),
          ]),
        ),
        Wrap(spacing: 6, runSpacing: 6, children: [
          for (final m in items)
            InkWell(
              borderRadius: BorderRadius.circular(10),
              onTap: () => showIngredientMatchInfo(context, m),
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  // Alert / Highlight lists: stronger tint and border, ingredient in bold.
                  color: Color(f.color).withValues(alpha: f.silent ? 0.10 : 0.18),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: Color(f.color).withValues(alpha: f.silent ? 0.35 : 0.7)),
                ),
                // When several of the list's words matched (e.g. "eggs" and "egg"), all of
                // them are shown after the ingredient.
                child: Text.rich(TextSpan(children: [
                  TextSpan(text: m.text),
                  if (m.terms.length > 1)
                    TextSpan(
                        text: '  ${m.terms.join(', ')}',
                        style: TextStyle(fontWeight: FontWeight.w400, color: context.muted, fontSize: 12)),
                ]), style: TextStyle(fontSize: 13, fontWeight: f.silent ? FontWeight.w400 : FontWeight.w700)),
              ),
            ),
        ]),
        const SizedBox(height: 6),
      ],
      const SizedBox(height: 4),
      Row(children: [
        Expanded(
          child: Text('Tap an ingredient to see what it is. Move or copy ingredients in My lists.',
              style: TextStyle(color: context.faint, fontSize: 12)),
        ),
        TextButton.icon(
          onPressed: () =>
              Navigator.of(context).push(MaterialPageRoute(builder: (_) => const FiltersScreen())),
          icon: const Icon(Icons.tune_rounded, size: 18),
          label: const Text('My lists'),
        ),
      ]),
    ]);
  }
}

/// A photo taken on the phone (file path), or a placeholder on the web.
Widget labelPhoto(String path, BoxFit fit) => kIsWeb
    ? const Center(child: Icon(Icons.image_outlined, color: Colors.white54, size: 40))
    : Image.file(File(path.replaceFirst('file://', '')),
        fit: fit,
        errorBuilder: (_, __, ___) => const Center(child: Icon(Icons.broken_image_outlined, color: Colors.white54)));
