import 'package:camera/camera.dart';
import 'package:flutter/material.dart';

import '../services/ocr.dart';
import 'label_scan_screen.dart';

/// The photos taken on [LabelCameraScreen].
class LabelPhotos {
  final String? ingredients;
  final String? nutrition;
  const LabelPhotos({this.ingredients, this.nutrition});
}

/// "No barcode?" entry point used by Home and the barcode scanner. On the phone
/// it opens the camera straight away (ingredients, then nutrition facts), then
/// shows the No barcode page with what was read. Where the camera can't be used
/// (web demo, no camera, permission refused) it opens the No barcode page directly.
Future<void> openLabelScan(BuildContext context) async {
  final nav = Navigator.of(context);
  if (!Ocr.available) {
    nav.push(MaterialPageRoute(builder: (_) => const LabelScanScreen()));
    return;
  }
  final photos = await nav.push<LabelPhotos>(
      MaterialPageRoute(builder: (_) => const LabelCameraScreen()));
  if (photos == null) return; // backed out
  nav.push(MaterialPageRoute(
    builder: (_) => LabelScanScreen(
      ingredientsPhoto: photos.ingredients,
      nutritionPhoto: photos.nutrition,
    ),
  ));
}

/// Full-screen camera that stays open for two shots: 1. the ingredients list,
/// 2. the Nutrition Facts panel (optional, can be skipped).
class LabelCameraScreen extends StatefulWidget {
  /// Only the ingredients photo (used for a barcode product with no ingredient list).
  final bool ingredientsOnly;
  const LabelCameraScreen({super.key, this.ingredientsOnly = false});

  @override
  State<LabelCameraScreen> createState() => _LabelCameraScreenState();
}

class _LabelCameraScreenState extends State<LabelCameraScreen> with WidgetsBindingObserver {
  CameraController? _controller;
  bool _starting = true;
  bool _taking = false;
  bool _torch = false;
  String? _ingredientsPath;

  bool get _onNutrition => _ingredientsPath != null;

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

  Future<void> _shoot() async {
    final c = _controller;
    if (c == null || !c.value.isInitialized || _taking) return;
    setState(() => _taking = true);
    try {
      final file = await c.takePicture();
      if (!mounted) return;
      if (widget.ingredientsOnly) {
        _ingredientsPath = file.path;
        _finish();
      } else if (!_onNutrition) {
        // Ingredients done: keep the camera on for the nutrition facts.
        setState(() => _ingredientsPath = file.path);
        ScaffoldMessenger.of(context)
          ..hideCurrentSnackBar()
          ..showSnackBar(const SnackBar(
            content: Text('Ingredients photo taken'),
            duration: Duration(seconds: 1),
          ));
      } else {
        _finish(nutrition: file.path);
      }
    } catch (e) {
      if (mounted) {
        ScaffoldMessenger.of(context)
            .showSnackBar(SnackBar(content: Text('Could not take the photo: $e')));
      }
    } finally {
      if (mounted) setState(() => _taking = false);
    }
  }

  void _finish({String? nutrition}) {
    Navigator.of(context).pop(LabelPhotos(ingredients: _ingredientsPath, nutrition: nutrition));
  }

  void _retakeIngredients() => setState(() => _ingredientsPath = null);

  @override
  Widget build(BuildContext context) {
    final c = _controller;
    final step = _onNutrition ? 2 : 1;
    final title = _onNutrition
        ? 'Take a picture of the nutrition facts'
        : 'Take a picture of the ingredients';
    final hint = _onNutrition
        ? 'Optional. Fit the Nutrition Facts panel in the frame, or tap Skip.'
        : 'Fit the whole ingredients list in the frame, flat and in good light.';

    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: Text(widget.ingredientsOnly ? 'Ingredients' : 'Step $step of 2'),
        actions: [
          IconButton(
            tooltip: 'Torch',
            icon: Icon(_torch ? Icons.flashlight_off_outlined : Icons.flashlight_on_outlined),
            onPressed: c == null ? null : _toggleTorch,
          ),
        ],
      ),
      body: Stack(
        fit: StackFit.expand,
        children: [
          if (c != null && c.value.isInitialized)
            Center(child: CameraPreview(c))
          else
            const Center(child: CircularProgressIndicator(color: Colors.white)),
          // Instruction banner at the top.
          Positioned(
            left: 16,
            right: 16,
            top: MediaQuery.of(context).padding.top + kToolbarHeight + 8,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              decoration: BoxDecoration(
                color: Colors.black.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(14),
              ),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Text(title,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white, fontSize: 20, fontWeight: FontWeight.w800)),
                const SizedBox(height: 4),
                Text(hint,
                    textAlign: TextAlign.center,
                    style: const TextStyle(color: Colors.white70, fontSize: 14)),
              ]),
            ),
          ),
          // Aiming frame
          Center(
            child: FractionallySizedBox(
              widthFactor: 0.86,
              heightFactor: 0.42,
              child: Container(
                decoration: BoxDecoration(
                  border: Border.all(color: Colors.white, width: 3),
                  borderRadius: BorderRadius.circular(20),
                ),
              ),
            ),
          ),
          // Controls
          Positioned(
            left: 16,
            right: 16,
            bottom: 28,
            child: SafeArea(
              top: false,
              child: Row(
                children: [
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: _onNutrition
                          ? TextButton.icon(
                              style: TextButton.styleFrom(foregroundColor: Colors.white),
                              onPressed: _taking ? null : _retakeIngredients,
                              icon: const Icon(Icons.replay_rounded),
                              label: const Text('Retake\ningredients'),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ),
                  _ShutterButton(onTap: c == null || _taking ? null : _shoot, busy: _taking),
                  Expanded(
                    child: Align(
                      alignment: Alignment.centerRight,
                      child: _onNutrition
                          ? FilledButton.tonal(
                              onPressed: _taking ? null : () => _finish(),
                              child: const Text('Skip'),
                            )
                          : const SizedBox.shrink(),
                    ),
                  ),
                ],
              ),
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
