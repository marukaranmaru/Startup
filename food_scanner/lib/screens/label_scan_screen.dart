import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../config.dart';
import '../services/app_state.dart';
import '../services/ingredient_filters.dart';
import '../services/product_submission.dart';
import '../services/label_reader.dart';
import '../services/ocr.dart';
import '../widgets/score_badge.dart';
import 'result_screen.dart';
import '../theme.dart';
import '../services/bug_report.dart';

/// For packages without a barcode: photograph the ingredients list (and,
/// optionally, the nutrition facts and the product itself), check the text the phone read, then score it.
class LabelScanScreen extends StatefulWidget {
  /// Photos already taken on the label camera; read as soon as the page opens.
  final String? ingredientsPhoto;
  final String? nutritionPhoto;
  /// Optional photo of the product itself, shown as its picture on the result.
  final String? productPhoto;
  /// Set when a barcode scan found nothing: the submission is saved under it.
  final String? barcode;
  /// From the label camera: read the photos and go straight to the result, no form.
  /// The form only shows if nothing could be read from the photos.
  final bool autoSubmit;
  /// Text already read from [ingredientsPhoto] (Scan Ingredients page), so it isn't read again.
  final String? ingredientsRawText;
  /// The ingredients were already shown against the user's lists (Scan Ingredients
  /// page): the name prompt shows only the Raw Ingredient Text link, not the list.
  final bool ingredientsChecked;
  /// The phone already buzzed for Alert lists, so it doesn't buzz again.
  final bool alertBuzzed;
  const LabelScanScreen(
      {super.key,
      this.ingredientsPhoto,
      this.nutritionPhoto,
      this.productPhoto,
      this.barcode,
      this.autoSubmit = false,
      this.ingredientsRawText,
      this.ingredientsChecked = false,
      this.alertBuzzed = false});

  @override
  State<LabelScanScreen> createState() => _LabelScanScreenState();
}

class _LabelScanScreenState extends State<LabelScanScreen> {
  final _name = TextEditingController();
  final _ingredients = TextEditingController();
  final _serving = TextEditingController();
  NutritionRead? _nutrition;
  bool _readingIngredients = false;
  bool _readingNutrition = false;
  /// The label's "Contains: ..." allergen statement, read from the ingredients photo.
  String _contains = '';
  late String? _productPhoto = widget.productPhoto;
  // Kept so each check can be saved (photos + text read) by ProductSubmission.
  String? _ingredientsPhoto, _nutritionPhoto, _ingredientsRaw, _nutritionRaw;
  /// What was last saved, so tapping Check again without changes doesn't save twice.
  String? _savedKey;
  /// Auto-submit couldn't read anything: show the form so the user can retake or type.
  bool _autoFailed = false;
  /// Bumped when the ingredients photo has been read, so the Enter Product Name step updates.
  final _readTick = ValueNotifier<int>(0);
  /// Buzzed for Alert lists on the name step, so the result page doesn't buzz again.
  late bool _buzzed = widget.alertBuzzed;

  @override
  void initState() {
    super.initState();
    final i = widget.ingredientsPhoto, n = widget.nutritionPhoto;
    if (i == null && n == null) return;
    WidgetsBinding.instance.addPostFrameCallback((_) async {
      if (!mounted) return;
      final reading = Future.wait([
        if (i != null) _readIngredientsFrom(() async => (i, widget.ingredientsRawText ?? await Ocr.read(i))),
        if (n != null) _readNutritionFrom(() async => (n, await Ocr.read(n))),
      ]);
      if (!widget.autoSubmit) return;
      // While the photos are read in the background, ask for the product's name (optional).
      final name = await _askName();
      if (name != null) _name.text = name;
      await reading;
      if (!mounted) return;
      if (_ingredients.text.trim().isEmpty && (_nutrition?.isEmpty ?? true)) {
        setState(() => _autoFailed = true);
        return;
      }
      _analyse(replace: true);
    });
  }

  @override
  void dispose() {
    _name.dispose();
    _ingredients.dispose();
    _serving.dispose();
    _readTick.dispose();
    super.dispose();
  }

  /// Takes or picks a photo; returns its path and the text read from it.
  Future<(String, String)?> _photoText(ImageSource source) async {
    final file = await ImagePicker().pickImage(source: source, maxWidth: 2400, imageQuality: 92);
    if (file == null) return null;
    return (file.path, await Ocr.read(file.path));
  }

  Future<void> _readIngredients(ImageSource source) => _readIngredientsFrom(() => _photoText(source));

  Future<void> _readIngredientsFrom(Future<(String, String)?> Function() read) async {
    setState(() => _readingIngredients = true);
    try {
      final r = await read();
      if (r == null || !mounted) return;
      final text = r.$2;
      _ingredientsPhoto = r.$1;
      _ingredientsRaw = text;
      final found = LabelReader.extractIngredients(text);
      _contains = LabelReader.extractContains(text);
      if (found.isEmpty) {
        _toast('No text found. Try again closer, with good light and the list flat.');
      } else {
        _ingredients.text = found;
      }
    } catch (e) {
      _toast('Could not read the photo: $e');
    } finally {
      if (mounted) setState(() => _readingIngredients = false);
      _readTick.value++;
    }
  }

  Future<void> _pickProductPhoto(ImageSource source) async {
    final file = await ImagePicker().pickImage(source: source, maxWidth: 1600, imageQuality: 88);
    if (file != null && mounted) setState(() => _productPhoto = file.path);
  }

  Future<void> _readNutrition(ImageSource source) => _readNutritionFrom(() => _photoText(source));

  Future<void> _readNutritionFrom(Future<(String, String)?> Function() read) async {
    setState(() => _readingNutrition = true);
    try {
      final r = await read();
      if (r == null || !mounted) return;
      final text = r.$2;
      _nutritionPhoto = r.$1;
      _nutritionRaw = text;
      _setNutrition(LabelReader.parseNutrition(text));
    } catch (e) {
      _toast('Could not read the photo: $e');
    } finally {
      if (mounted) setState(() => _readingNutrition = false);
    }
  }

  void _setNutrition(NutritionRead n) {
    if (n.isEmpty) {
      _toast('No nutrition values found. Try a sharper photo of the Nutrition Facts panel.');
      return;
    }
    setState(() {
      _nutrition = n;
      final g = n.servingGrams;
      _serving.text = g == null ? '' : (g == g.roundToDouble() ? g.toStringAsFixed(0) : g.toString());
    });
  }

  void _toast(String m) {
    if (mounted) ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text(m)));
  }

  void _useSample() {
    const label = 'INGREDIENTS: Whole grain oats, sugar, canola oil, rice flour, honey, salt, '
        'soy lecithin, natural flavor, BHT for freshness. CONTAINS: SOY.';
    _name.text = 'Sample granola bar';
    _ingredients.text = LabelReader.extractIngredients(label);
    _contains = LabelReader.extractContains(label);
    _setNutrition(LabelReader.parseNutrition('Nutrition Facts\nServing size 2 bars (42g)\nCalories 190\n'
        'Total Fat 7g\nSaturated Fat 1g\nSodium 180mg\nDietary Fiber 2g\nTotal Sugars 11g\nProtein 3g'));
  }

  /// "Enter Product Name" step shown after the photos (auto-submit). Skip leaves the name empty.
  /// Below the name, the ingredients read from the photo are shown sorted into the user's
  /// ingredient rule lists (filled in as soon as the photo has been read).
  Future<String?> _askName() {
    final c = TextEditingController();
    return showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Enter Product Name (optional)'),
        content: SizedBox(
          width: double.maxFinite,
          child: SingleChildScrollView(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, mainAxisSize: MainAxisSize.min, children: [
              TextField(
                controller: c,
                autofocus: true,
                textCapitalization: TextCapitalization.words,
                decoration: const InputDecoration(hintText: 'e.g. Granola bar'),
                onSubmitted: (v) => Navigator.of(ctx).pop(v.trim()),
              ),
              if (widget.ingredientsChecked)
                Padding(
                  padding: const EdgeInsets.only(top: 12),
                  child: TextButton.icon(
                    style: TextButton.styleFrom(padding: EdgeInsets.zero),
                    onPressed: () => _showRawText(ctx),
                    icon: const Icon(Icons.notes_rounded, size: 18),
                    label: const Text('Raw Ingredient Text'),
                  ),
                )
              else ...[
              const SizedBox(height: 18),
              Text('Ingredients',
                  style: Theme.of(ctx).textTheme.titleMedium!.copyWith(fontWeight: FontWeight.w800)),
              const SizedBox(height: 6),
              ListenableBuilder(
                listenable: Listenable.merge([_readTick, AppState.I]),
                builder: (ctx, _) {
                  if (_readingIngredients || (widget.ingredientsPhoto != null && _readTick.value == 0)) {
                    return Row(children: [
                      const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2)),
                      const SizedBox(width: 10),
                      Text('Reading the ingredients…', style: TextStyle(color: ctx.muted)),
                    ]);
                  }
                  final text = _ingredients.text.trim();
                  if (text.isEmpty && _contains.trim().isEmpty) {
                    return Text('No ingredients could be read from the photo.', style: TextStyle(color: ctx.muted));
                  }
                  final items = LabelReader.buildProduct(name: '', ingredients: text, contains: _contains).listItems;
                  // Alert lists this product breaks: banner on top, and the phone buzzes once.
                  final alerts = IngredientFilters.alertsFor(items, AppState.I.filters);
                  if (alerts.isNotEmpty && !_buzzed) {
                    _buzzed = true;
                    alertVibrate();
                  }
                  return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    for (final (f, hits) in alerts) AlertBanner(list: f, items: hits),
                    GroupedIngredients(items),
                    // Link to the text exactly as the phone read it from the photo.
                    Align(
                      alignment: Alignment.centerLeft,
                      child: TextButton.icon(
                        style: TextButton.styleFrom(padding: EdgeInsets.zero),
                        onPressed: () => _showRawText(ctx),
                        icon: const Icon(Icons.notes_rounded, size: 18),
                        label: const Text('Raw Ingredient Text'),
                      ),
                    ),
                  ]);
                },
              ),
              ],
            ]),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(null), child: const Text('Skip')),
          FilledButton(onPressed: () => Navigator.of(ctx).pop(c.text.trim()), child: const Text('Check how healthy it is')),
        ],
      ),
    );
  }

  String get _rawText =>
      (_ingredientsRaw ?? '').trim().isNotEmpty ? _ingredientsRaw!.trim() : _ingredients.text.trim();

  void _showRawText(BuildContext ctx) => showRawIngredientText(ctx, _rawText);

  /// [replace]: swap this page for the result (auto-submit), so Back goes to where the scan started.
  void _analyse({bool replace = false}) {
    final ingredients = _ingredients.text.trim();
    if (ingredients.isEmpty && (_nutrition?.isEmpty ?? true)) {
      _toast('Add a photo of the ingredients first.');
      return;
    }
    final grams = double.tryParse(_serving.text.trim().replaceAll(',', '.'));
    final product = LabelReader.buildProduct(
      name: _name.text,
      ingredients: ingredients,
      contains: _contains,
      nutrition: _nutrition,
      servingGrams: grams,
      productPhoto: _productPhoto,
    );
    final n = _nutrition;
    final key = [_ingredientsPhoto, _nutritionPhoto, _productPhoto, ingredients, _name.text, grams].join('|');
    if (key != _savedKey) {
      _savedKey = key;
      ProductSubmission.save(
        barcode: widget.barcode,
        ingredientsPhoto: _ingredientsPhoto,
        nutritionPhoto: _nutritionPhoto,
        productPhoto: _productPhoto,
        ingredientsRawText: _ingredientsRaw,
        nutritionRawText: _nutritionRaw,
        ingredientsText: ingredients,
        containsText: _contains,
        productName: _name.text,
        nutrition: n?.values,
        nutritionPer100g: n?.per100g,
        servingGrams: grams,
      );
    }
    final route = MaterialPageRoute(
        builder: (_) => ResultScreen(
            barcode: widget.barcode ?? '', product: product, alertBuzzed: _buzzed, rawIngredientsText: _rawText));
    if (replace) {
      Navigator.of(context).pushReplacement(route);
    } else {
      Navigator.of(context).push(route);
    }
  }

  @override
  Widget build(BuildContext context) {
    final t = Theme.of(context).textTheme;
    final n = _nutrition;
    final needsServing = n != null && !n.per100g;
    if (widget.autoSubmit && !_autoFailed) {
      // Photos from the camera are being read; the result opens by itself.
      return Scaffold(
        appBar: AppBar(title: Text(widget.barcode == null ? 'No Barcode' : 'Add This Product')),
        body: Center(
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            const CircularProgressIndicator(),
            const SizedBox(height: 18),
            Text('Reading your photos…', style: t.titleMedium!.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(height: 6),
            Text('Checking how healthy it is', style: t.bodyMedium!.copyWith(color: context.muted)),
          ]),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(
        title: Text(widget.barcode == null ? 'No Barcode' : 'Add This Product'),
        actions: [
          ReportBugButton(
            screen: 'Photo flow (ingredients form)',
            details: () => {
              if (widget.barcode != null) 'barcode': widget.barcode,
              'ingredients_text': _ingredients.text,
              if ((_ingredientsRaw ?? '').isNotEmpty) 'raw_ingredients_text': _ingredientsRaw,
            },
          ),
        ],
      ),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 32),
        children: [
          Text(
              widget.barcode == null
                  ? 'Take a photo of the ingredients list. Add the Nutrition Facts too for a full score.'
                  : 'Barcode ${widget.barcode} isn\'t in our database yet. A photo of the ingredients '
                      'is all we need; nutrition facts and a product photo help too. We\'ll add it for '
                      'everyone once it\'s checked.',
              style: t.bodyLarge!.copyWith(color: context.muted)),
          if (!Ocr.available) ...[
            const SizedBox(height: 10),
            Text('Reading photos works in the Android app. Here you can type the ingredients or try a sample.',
                style: t.bodyMedium!.copyWith(color: context.amberText)),
            Align(
              alignment: Alignment.centerLeft,
              child: TextButton(onPressed: _useSample, child: const Text('Try a sample label')),
            ),
          ],
          const SizedBox(height: 16),
          _Step(
            number: 1,
            title: 'Ingredients',
            busy: _readingIngredients,
            onCamera: Ocr.available ? () => _readIngredients(ImageSource.camera) : null,
            onGallery: Ocr.available ? () => _readIngredients(ImageSource.gallery) : null,
            child: TextField(
              controller: _ingredients,
              minLines: 3,
              maxLines: 8,
              textCapitalization: TextCapitalization.sentences,
              decoration: InputDecoration(
                hintText: 'The ingredients the phone reads show here. Fix any mistakes, or type them.',
                helperText: _contains.isEmpty ? null : 'Contains: $_contains',
                helperMaxLines: 2,
              ),
            ),
          ),
          const SizedBox(height: 14),
          _Step(
            number: 2,
            title: 'Nutrition Facts (optional)',
            busy: _readingNutrition,
            onCamera: Ocr.available ? () => _readNutrition(ImageSource.camera) : null,
            onGallery: Ocr.available ? () => _readNutrition(ImageSource.gallery) : null,
            child: n == null
                ? Text('Without them the score uses the ingredients only.',
                    style: TextStyle(color: context.muted))
                : Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(n.per100g ? 'Read per 100 g' : 'Read per serving',
                        style: const TextStyle(fontWeight: FontWeight.w600)),
                    const SizedBox(height: 6),
                    Wrap(spacing: 6, runSpacing: 6, children: [
                      for (final e in n.values.entries)
                        Chip(
                          visualDensity: VisualDensity.compact,
                          label: Text('${_label(e.key)} ${_value(e.key, e.value)}'),
                        ),
                    ]),
                    if (needsServing) ...[
                      const SizedBox(height: 10),
                      TextField(
                        controller: _serving,
                        keyboardType: const TextInputType.numberWithOptions(decimal: true),
                        decoration: const InputDecoration(
                          labelText: 'Serving size in grams (or ml)',
                          helperText: 'Needed to compare with other foods. It is on the label, e.g. "(42g)".',
                          isDense: true,
                        ),
                      ),
                    ],
                  ]),
          ),
          const SizedBox(height: 14),
          _Step(
            number: 3,
            title: 'Product Photo (optional)',
            busy: false,
            onCamera: Ocr.available ? () => _pickProductPhoto(ImageSource.camera) : null,
            onGallery: Ocr.available ? () => _pickProductPhoto(ImageSource.gallery) : null,
            child: _productPhoto == null
                ? Text('A picture of the package, shown on the result.',
                    style: TextStyle(color: context.muted))
                : Row(children: [
                    ProductThumb(url: _productPhoto, size: 64),
                    const SizedBox(width: 10),
                    TextButton(
                        onPressed: () => setState(() => _productPhoto = null), child: const Text('Remove')),
                  ]),
          ),
          const SizedBox(height: 14),
          TextField(
            controller: _name,
            textCapitalization: TextCapitalization.sentences,
            decoration: const InputDecoration(
              labelText: 'Product name (optional)',
              prefixIcon: Icon(Icons.label_outline_rounded),
              isDense: true,
            ),
          ),
          const SizedBox(height: 20),
          FilledButton.icon(
            onPressed: _readingIngredients || _readingNutrition ? null : _analyse,
            icon: const Icon(Icons.health_and_safety_outlined),
            label: const Text('Check how healthy it is'),
          ),
        ],
      ),
    );
  }

  static String _label(String key) => switch (key) {
        'energy-kcal' => 'Calories',
        'energy-kj' => 'Energy',
        'fat' => 'Fat',
        'saturated-fat' => 'Sat. fat',
        'sugars' => 'Sugars',
        'fiber' => 'Fiber',
        'proteins' => 'Protein',
        'sodium' => 'Sodium',
        'salt' => 'Salt',
        _ => key,
      };

  static String _value(String key, double v) {
    String f(double x) => x >= 10 ? x.toStringAsFixed(0) : x.toStringAsFixed(1);
    return switch (key) {
      'energy-kcal' => '${f(v)} kcal',
      'energy-kj' => '${f(v)} kJ',
      'sodium' => '${f(v * 1000)} mg',
      _ => '${f(v)} g',
    };
  }
}

class _Step extends StatelessWidget {
  final int number;
  final String title;
  final bool busy;
  final VoidCallback? onCamera;
  final VoidCallback? onGallery;
  final Widget child;
  const _Step({
    required this.number,
    required this.title,
    required this.busy,
    required this.onCamera,
    required this.onGallery,
    required this.child,
  });

  @override
  Widget build(BuildContext context) {
    final green = Theme.of(context).colorScheme.primary;
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(color: context.card, borderRadius: BorderRadius.circular(16)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Row(children: [
          CircleAvatar(
            radius: 13,
            backgroundColor: green,
            child: Text('$number', style: const TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
          ),
          const SizedBox(width: 10),
          Expanded(child: Text(title, style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16))),
          if (busy) const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2)),
        ]),
        if (onCamera != null) ...[
          const SizedBox(height: 10),
          Row(children: [
            Expanded(
              child: FilledButton.tonalIcon(
                onPressed: busy ? null : onCamera,
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('Take photo'),
              ),
            ),
            const SizedBox(width: 8),
            Expanded(
              child: OutlinedButton.icon(
                onPressed: busy ? null : onGallery,
                icon: const Icon(Icons.photo_library_outlined),
                label: const Text('From gallery'),
              ),
            ),
          ]),
        ],
        const SizedBox(height: 10),
        child,
      ]),
    );
  }
}
