import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';

import '../services/ocr.dart';
import 'ingredient_match_screen.dart';
import 'label_scan_screen.dart';
import 'scanner_screen.dart' show CameraBanner, CameraDim, cameraHighlight;

/// The photos taken on [LabelCameraScreen].
class LabelPhotos {
  final String? ingredients;
  final String? nutrition;
  final String? product;
  const LabelPhotos({this.ingredients, this.nutrition, this.product});
}

/// "Scan Ingredients" entry point used by Home and the barcode scanner. On the
/// phone it opens the camera for the ingredients list, then the
/// [IngredientMatchScreen] shows which ingredients are on the user's lists, with
/// **Retake** (back to the camera) and **Next** (camera for the Nutrition Facts
/// and the product photo, both optional, then the result). Where the camera
/// can't be used (web demo, no camera, permission refused) it opens the No
/// barcode page directly.
///
/// [barcode] is set when a barcode scan found nothing, so the photos are submitted
/// under that barcode.
///
/// [firstPhoto] is an ingredients photo already taken (with the shutter on the
/// barcode scanner): it goes straight to the Your Ingredients page; Retake
/// opens this camera.
Future<void> openLabelScan(BuildContext context, {String? barcode, String? firstPhoto}) async {
  final nav = Navigator.of(context);
  if (!Ocr.available) {
    nav.push(MaterialPageRoute(builder: (_) => LabelScanScreen(barcode: barcode)));
    return;
  }
  var taken = firstPhoto;
  while (true) {
    String? photo;
    if (taken != null) {
      photo = taken;
      taken = null;
    } else {
      final shot = await nav.push<LabelPhotos>(
          MaterialPageRoute(builder: (_) => LabelCameraScreen(ingredientsOnly: true, notFoundBarcode: barcode)));
      if (shot == null) return; // backed out
      photo = shot.ingredients;
    }
    if (photo == null) {
      // Camera unavailable: the No barcode page can use the system camera or gallery.
      nav.push(MaterialPageRoute(builder: (_) => LabelScanScreen(barcode: barcode)));
      return;
    }
    final shotPath = photo;
    final retake = await nav
        .push<bool>(MaterialPageRoute(builder: (_) => IngredientMatchScreen(photo: shotPath, barcode: barcode)));
    if (retake != true) return;
  }
}

/// Full-screen camera that stays open for three shots: 1. the ingredients list,
/// 2. the Nutrition Facts panel (optional), 3. the front of the product
/// (optional, shown as its picture on the result). Steps 2 and 3 can be skipped.
class LabelCameraScreen extends StatefulWidget {
  /// Only the ingredients photo (used for a barcode product with no ingredient list).
  final bool ingredientsOnly;

  /// Set when a scanned barcode wasn't found: the first step says so.
  final String? notFoundBarcode;

  /// 2 starts at the Nutrition Facts (the ingredients photo was taken already):
  /// returns only the nutrition and product photos.
  final int startStep;
  const LabelCameraScreen({super.key, this.ingredientsOnly = false, this.notFoundBarcode, this.startStep = 1});

  @override
  State<LabelCameraScreen> createState() => _LabelCameraScreenState();
}

class _LabelCameraScreenState extends State<LabelCameraScreen> with WidgetsBindingObserver {
  CameraController? _controller;
  bool _starting = true;
  bool _taking = false;
  bool _torch = false;
  String? _ingredientsPath;
  String? _nutritionPath;

  /// 1 = ingredients, 2 = nutrition facts, 3 = product photo.
  late int _step = widget.startStep;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _start();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _controller?.dispose();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    final c = _controller;
    if (state == AppLifecycleState.inactive) {
      if (c != null && c.value.isInitialized) {
        _controller = null;
        c.dispose();
      }
    } else if (state == AppLifecycleState.resumed && _controller == null && !_starting) {
      _start();
    }
  }

  Future<void> _start() async {
    setState(() => _starting = true);
    try {
      final cameras = await availableCameras();
      if (cameras.isEmpty) throw CameraException('none', 'No camera found');
      final back = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      final c = CameraController(back, ResolutionPreset.high, enableAudio: false);
      await c.initialize();
      try {
        await c.setFlashMode(FlashMode.off);
      } catch (_) {}
      if (!mounted) {
        c.dispose();
        return;
      }
      setState(() {
        _controller = c;
        _torch = false;
        _starting = false;
      });
    } catch (_) {
      // Camera unavailable or permission refused: fall back to the No barcode
      // page, which can still take photos with the system camera or the gallery.
      if (mounted) Navigator.of(context).pop(const LabelPhotos());
    }
  }

  Future<void> _toggleTorch() async {
    final c = _controller;
    if (c == null) return;
    try {
      await c.setFlashMode(_torch ? FlashMode.off : FlashMode.torch);
      setState(() => _torch = !_torch);
    } catch (_) {}
  }

  /// Shutter: takes the photo for this step. The flash, when on, stays on for it.
  Future<void> _shoot() async {
    final c = _controller;
    if (c == null || !c.value.isInitialized || _taking) return;
    setState(() => _taking = true);
    try {
      final file = await c.takePicture();
      if (!mounted) return;
      _useFile(file.path);
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(SnackBar(content: Text('Could not take the photo: $e')));
      }
    } finally {
      if (mounted) setState(() => _taking = false);
    }
  }

  /// Gallery +: use a photo already on the phone for this step (same as a shot).
  Future<void> _fromGallery() async {
    if (_taking) return;
    try {
      final f = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2400, imageQuality: 92);
      if (f == null || !mounted) return;
      _useFile(f.path);
    } catch (_) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(const SnackBar(content: Text('Could not open the gallery.')));
      }
    }
  }

  /// A photo for the current step (from the shutter or the gallery).
  void _useFile(String path) {
    if (widget.ingredientsOnly) {
      _ingredientsPath = path;
      _finish();
    } else if (_step == 1) {
      // Ingredients done: keep the camera on for the nutrition facts.
      setState(() {
        _ingredientsPath = path;
        _step = 2;
      });
      _taken('Ingredients photo taken');
    } else if (_step == 2) {
      // Nutrition facts done: keep the camera on for the product photo.
      setState(() {
        _nutritionPath = path;
        _step = 3;
      });
      _taken('Nutrition facts photo taken');
    } else {
      _finish(product: path);
    }
  }

  void _taken(String message) => ScaffoldMessenger.of(context)
    ..hideCurrentSnackBar()
    ..showSnackBar(SnackBar(content: Text(message), duration: const Duration(seconds: 1)));

  void _finish({String? product}) {
    Navigator.of(context).pop(LabelPhotos(ingredients: _ingredientsPath, nutrition: _nutritionPath, product: product));
  }

  /// Skip: on step 2 go on to the product photo; on step 3 finish.
  void _skip() {
    if (_step == 2) {
      setState(() {
        _nutritionPath = null;
        _step = 3;
      });
    } else {
      _finish();
    }
  }

  /// Back one step to take that photo again.
  void _back() => setState(() {
        if (_step == 3) {
          _nutritionPath = null;
          _step = 2;
        } else {
          _ingredientsPath = null;
          _step = 1;
        }
      });

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    final step = _step;
    // Small lead-in, then what to photograph in big letters so it catches the eye.
    final nf = widget.notFoundBarcode;
    final (String? lead, String title, String hint) = switch (step) {
      2 => ('Take a picture of the', 'Nutrition Facts', 'Optional. Or tap Skip.'),
      3 => ('Take a picture of the', 'Product', 'Optional: the front of the pack. Or tap Skip.'),
      _ => nf != null
          ? ('Barcode $nf', 'Not Found', 'Take a picture of the Ingredients to add it.')
          : ('Take a picture of the', 'Ingredients', 'Fit the whole list in the frame.'),
    };
    // Retake goes back a step, but not before the step this camera started at.
    final canRetake = step > widget.startStep;
    final canSkip = step > 1;

    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: Text(widget.ingredientsOnly ? 'Ingredients' : 'Step $step of 3'),
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (c != null && c.value.isInitialized)
            Center(child: CameraPreview(c))
          else
            const Center(child: CircularProgressIndicator(color: Colors.white)),
          // Dims everything outside the aiming frame (same size as the frame below).
          LayoutBuilder(
            builder: (context, box) => CameraDim(frame: Size(box.maxWidth * 0.92, box.maxHeight * 0.52)),
          ),
          // Instruction banner at the top.
          Positioned(
            left: 16,
            right: 16,
            top: MediaQuery.of(context).padding.top + kToolbarHeight + 8,
            child: CameraBanner(lead: lead, title: title, hint: hint),
          ),
          // Aiming frame
          Center(
            child: FractionallySizedBox(
              widthFactor: 0.92,
              heightFactor: 0.52,
              child: Container(
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.white, width: 3),
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
            ),
          ),
          // Controls (Dec 2026, same layout as the Ingredient camera): Flash on the
          // left of the shutter, Gallery + on the right, both small and subtle near the
          // edges; Retake and Skip in a quiet row underneath.
          Positioned(
            left: 10,
            right: 10,
            bottom: 20,
            child: SafeArea(
              top: false,
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Row(children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: _SmallRoundButton(
                        icon: _torch ? Icons.flash_on_rounded : Icons.flash_off_rounded,
                        label: _torch ? 'Flash on' : 'Flash off',
                        active: _torch,
                        onTap: c == null || _taking ? null : _toggleTorch,
                      ),
                    ),
                  ),
                  _ShutterButton(onTap: c == null || _taking ? null : _shoot, busy: _taking),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: _SmallRoundButton(
                        icon: Icons.photo_library_outlined,
                        label: 'Gallery',
                        plus: true,
                        onTap: _taking ? null : _fromGallery,
                      ),
                    ),
                  ),
                ]),
                if (canRetake || canSkip) ...[
                  const SizedBox(height: 14),
                  Row(children: [
                    if (canRetake)
                      _QuietButton(
                        icon: Icons.replay_rounded,
                        label: step == 3 ? 'Retake nutrition' : 'Retake ingredients',
                        onTap: _taking ? null : _back,
                      ),
                    const Spacer(),
                    if (canSkip)
                      _QuietButton(
                        icon: Icons.skip_next_rounded,
                        label: 'Skip',
                        trailingIcon: true,
                        onTap: _taking ? null : _skip,
                      ),
                  ]),
                ],
              ]),
            ),
          ),
        ],
      ),
    );
  }
}

class _ShutterButton extends StatelessWidget {
  final VoidCallback? onTap;
  final bool busy;
  const _ShutterButton({required this.onTap, required this.busy});

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      label: 'Take picture',
      child: GestureDetector(
        onTap: onTap,
        child: Container(
          width: 78,
          height: 78,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            border: Border.all(color: Colors.white, width: 5),
          ),
          padding: const EdgeInsets.all(5),
          child: Container(
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: onTap == null ? Colors.white54 : Colors.white,
            ),
            child: busy
                ? const Padding(
                    padding: EdgeInsets.all(18),
                    child: CircularProgressIndicator(strokeWidth: 3),
                  )
                : null,
          ),
        ),
      ),
    );
  }
}

/// Small subtle round camera button (Flash, Gallery +) with a small grey label.
class _SmallRoundButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  final bool plus;
  final VoidCallback? onTap;
  const _SmallRoundButton(
      {required this.icon, required this.label, this.active = false, this.plus = false, this.onTap});

  @override
  Widget build(BuildContext context) => Semantics(
        button: true,
        label: label,
        child: GestureDetector(
          onTap: onTap,
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            SizedBox(
              width: 40,
              height: 40,
              child: Stack(clipBehavior: Clip.none, children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: active ? cameraHighlight : Colors.black.withValues(alpha: 0.25),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.5), width: 1),
                  ),
                  child: Icon(icon, color: active ? Colors.black : Colors.white, size: 18),
                ),
                if (plus)
                  Positioned(
                    right: -2,
                    bottom: -2,
                    child: Container(
                      width: 15,
                      height: 15,
                      decoration: BoxDecoration(
                        shape: BoxShape.circle,
                        color: const Color(0xFF16191B),
                        border: Border.all(color: Colors.white.withValues(alpha: 0.7), width: 1),
                      ),
                      child: const Icon(Icons.add_rounded, color: Colors.white, size: 10),
                    ),
                  ),
              ]),
            ),
            const SizedBox(height: 4),
            Text(label, style: const TextStyle(color: Colors.white70, fontSize: 11)),
          ]),
        ),
      );
}

/// Retake / Skip: a quiet see-through pill, so it doesn't overpower the shutter.
class _QuietButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool trailingIcon;
  final VoidCallback? onTap;
  const _QuietButton({required this.icon, required this.label, this.trailingIcon = false, this.onTap});

  @override
  Widget build(BuildContext context) {
    final ic = Icon(icon, color: Colors.white70, size: 18);
    return Material(
      color: Colors.black.withValues(alpha: 0.30),
      shape: StadiumBorder(side: BorderSide(color: Colors.white.withValues(alpha: 0.25))),
      child: InkWell(
        customBorder: const StadiumBorder(),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            if (!trailingIcon) ...[ic, const SizedBox(width: 6)],
            Text(label, style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600)),
            if (trailingIcon) ...[const SizedBox(width: 4), ic],
          ]),
        ),
      ),
    );
  }
}
