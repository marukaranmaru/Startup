import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:image_picker/image_picker.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../services/catalog.dart';
import '../services/ocr.dart';
import '../services/off_api.dart';
import '../services/shared_lists.dart';

/// Highlight colour on the camera screens (not-found frame).
const cameraHighlight = Color(0xFFFFD54F);

/// The banner at the top of every camera screen (same style as the Ingredients
/// camera): a small lead-in, the key word big and bold, and one short line.
class CameraBanner extends StatelessWidget {
  final String? lead;
  final String title;
  final String hint;
  const CameraBanner({super.key, this.lead, required this.title, required this.hint});

  /// Subtle (Dec 2026): a slim, see-through dark pill with a small bold title and
  /// a short grey hint, instead of a big solid green box with 32 px text.
  @override
  Widget build(BuildContext context) {
    return Center(
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 9),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.38),
          borderRadius: BorderRadius.circular(18),
          border: Border.all(color: Colors.white.withValues(alpha: 0.12)),
        ),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          Text.rich(
            TextSpan(children: [
              if (lead != null) TextSpan(text: '$lead ', style: const TextStyle(fontWeight: FontWeight.w500)),
              TextSpan(text: title, style: const TextStyle(fontWeight: FontWeight.w800)),
            ]),
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white, fontSize: 17, height: 1.2),
          ),
          const SizedBox(height: 2),
          Text(hint,
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white.withValues(alpha: 0.75), fontSize: 12.5)),
        ]),
      ),
    );
  }
}

/// Dims the camera picture around the aiming frame, so the frame (left at full
/// brightness) stands out. Used on both camera screens.
class CameraDim extends StatelessWidget {
  final Size frame;
  final double radius;
  const CameraDim({super.key, required this.frame, this.radius = 20});

  @override
  Widget build(BuildContext context) => IgnorePointer(
        child: CustomPaint(size: Size.infinite, painter: _DimPainter(frame, radius)),
      );
}

class _DimPainter extends CustomPainter {
  final Size frame;
  final double radius;
  _DimPainter(this.frame, this.radius);

  @override
  void paint(Canvas canvas, Size size) {
    final hole = RRect.fromRectAndRadius(
        Rect.fromCenter(center: size.center(Offset.zero), width: frame.width, height: frame.height),
        Radius.circular(radius));
    final path = Path()
      ..fillType = PathFillType.evenOdd
      ..addRect(Offset.zero & size)
      ..addRRect(hole);
    canvas.drawPath(path, Paint()..color = Colors.black.withValues(alpha: 0.55));
  }

  @override
  bool shouldRepaint(_DimPainter old) => old.frame != frame || old.radius != radius;
}

/// Full-screen camera for a barcode or the ingredients, on one screen.
///
/// * A barcode in the frame is looked up (our table, then Open Food Facts). If
///   we have it, the barcode is returned and Home opens the result. If not, the
///   screen stays open, says it wasn't found, and asks for the ingredients photo,
///   which is then saved under that barcode.
/// * The shutter takes the ingredients photo right here; the result is a
///   [ScannerScreen.photoResult] and Home opens the Your Ingredients page.
///
/// Also reads the QR code of a shared ingredient list ("FSLIST:<code>"). With
/// [listQr] it only reads QR codes (used by Import list > Scan QR code).
class ScannerScreen extends StatefulWidget {
  final bool listQr;

  /// Open in Ingredient mode (Home's Ingredient button) instead of Barcode mode.
  final bool startWithIngredients;
  const ScannerScreen({super.key, this.listQr = false, this.startWithIngredients = false});

  /// Returned when the ingredients photo can't be taken here (web build, no
  /// camera): the caller opens the Scan Ingredients camera instead.
  static const usePhotos = '__photos__';

  /// Returned with a barcode that wasn't found when the photo couldn't be
  /// taken here: '__photos__:<barcode>'.
  static String? usePhotosBarcode(String result) =>
      result.startsWith('$usePhotos:') ? result.substring(usePhotos.length + 1) : null;

  /// Result when the ingredients photo was taken with the shutter:
  /// '__photo__:<barcode or empty>|<file path>'.
  static const _photoPrefix = '__photo__:';

  /// The ingredients photo (and the not-found barcode, if any) when [result]
  /// is one, else null.
  static ({String path, String? barcode})? photoResult(String result) {
    if (!result.startsWith(_photoPrefix)) return null;
    final rest = result.substring(_photoPrefix.length);
    final bar = rest.indexOf('|');
    if (bar < 0) return (path: rest, barcode: null);
    final code = rest.substring(0, bar);
    return (path: rest.substring(bar + 1), barcode: code.isEmpty ? null : code);
  }

  @override
  State<ScannerScreen> createState() => _ScannerScreenState();
}

class _ScannerScreenState extends State<ScannerScreen> with SingleTickerProviderStateMixin {
  /// Drives the moving scan line (barcode / QR) and the swipe-hint arrow.
  late final AnimationController _anim = AnimationController(vsync: this, duration: const Duration(milliseconds: 1800))
    ..repeat(reverse: true);

  late final _controller = MobileScannerController(
    detectionSpeed: DetectionSpeed.noDuplicates,
    formats: widget.listQr
        ? const [BarcodeFormat.qrCode]
        : const [
            BarcodeFormat.ean13,
            BarcodeFormat.ean8,
            BarcodeFormat.upcA,
            BarcodeFormat.upcE,
            BarcodeFormat.code128,
            BarcodeFormat.qrCode, // shared ingredient lists
          ],
  );
  bool _done = false;
  bool _taking = false;

  /// Barcode being looked up right now.
  String? _checking;

  /// Scanned barcode that isn't in our table or Open Food Facts: the ingredients
  /// photo will be saved under it.
  String? _missing;

  /// Ingredient mode (right-hand toggle at the bottom): barcodes are ignored
  /// and the shutter is shown, on this same screen. Barcode mode is the left one.
  late bool _photoMode = widget.startWithIngredients;

  @override
  void dispose() {
    _anim.dispose();
    _controller.dispose();
    super.dispose();
  }

  void _pop(String v) {
    _done = true;
    Navigator.of(context).pop(v);
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done || _taking || _photoMode || _checking != null) return;
    for (final b in capture.barcodes) {
      final v = b.rawValue;
      if (v == null || v.isEmpty) continue;
      if (widget.listQr || v.toUpperCase().startsWith(SharedLists.qrPrefix)) {
        _pop(v);
      } else if (v != _missing) {
        _lookUp(v);
      }
      return;
    }
  }

  /// Is the barcode in our table or Open Food Facts? Found (or the check
  /// failed): back to Home, which opens the result. Not found: stay here.
  Future<void> _lookUp(String code) async {
    setState(() => _checking = code);
    var found = true;
    try {
      if (await CatalogApi.saved(code) == null) {
        found = await OffApi.fetch(code) != null;
      }
    } catch (_) {
      found = true; // couldn't check: the result page handles it
    }
    if (!mounted || _done || _photoMode) return;
    if (found) {
      _pop(code);
    } else {
      setState(() {
        _checking = null;
        _missing = code;
      });
    }
  }

  /// Shutter: takes the ingredients photo right here. The barcode reader lets
  /// go of the camera, the photo camera takes one shot, and the screen returns
  /// it so Home opens the Your Ingredients page.
  Future<void> _takeIngredientsPhoto() async {
    if (_done || _taking) return;
    final code = _missing;
    if (!Ocr.available) {
      _pop(code == null ? ScannerScreen.usePhotos : '${ScannerScreen.usePhotos}:$code');
      return;
    }
    setState(() {
      _taking = true;
      _checking = null;
    });
    CameraController? cam;
    try {
      await _controller.stop();
      final cameras = await availableCameras();
      if (cameras.isEmpty) throw CameraException('none', 'No camera found');
      final back = cameras.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.back,
        orElse: () => cameras.first,
      );
      cam = CameraController(back, ResolutionPreset.high, enableAudio: false);
      await cam.initialize();
      try {
        // Flash button on: keep the light on for the shot (the barcode reader's
        // torch goes off when it lets go of the camera).
        await cam.setFlashMode(_flashOn ? FlashMode.torch : FlashMode.off);
      } catch (_) {}
      // Let auto focus and exposure settle on the label.
      await Future.delayed(const Duration(milliseconds: 400));
      final file = await cam.takePicture();
      if (mounted) _pop('${ScannerScreen._photoPrefix}${code ?? ''}|${file.path}');
    } catch (_) {
      // Couldn't take it here: fall back to the Scan Ingredients camera.
      if (mounted) _pop(code == null ? ScannerScreen.usePhotos : '${ScannerScreen.usePhotos}:$code');
    } finally {
      await cam?.dispose();
    }
  }

  /// Gallery button (Ingredient mode only, right of the shutter): use a photo of
  /// the ingredients already on the phone. It goes to the Your Ingredients page,
  /// the same as a shutter photo.
  Future<void> _fromGallery() async {
    if (_done || _taking || _checking != null || !_photoMode) return;
    final XFile? file;
    try {
      file = await ImagePicker().pickImage(source: ImageSource.gallery, maxWidth: 2400, imageQuality: 92);
    } catch (_) {
      _say('Could not open the gallery.');
      return;
    }
    if (file == null || !mounted || _done) return; // picker closed
    if (!Ocr.available) {
      _pop(_missing == null ? ScannerScreen.usePhotos : '${ScannerScreen.usePhotos}:$_missing');
    } else {
      _pop('${ScannerScreen._photoPrefix}${_missing ?? ''}|${file.path}');
    }
  }

  /// Swipe right: Ingredient mode. Swipe left: Barcode mode. Ignored while busy
  /// or when the swipe is too slow to be meant.
  void _onSwipe(DragEndDetails d) {
    final v = d.primaryVelocity ?? 0;
    if (v.abs() < 300 || _taking || _checking != null || _done) return;
    final toIngredients = v > 0;
    if (toIngredients != _photoMode) setState(() => _photoMode = toIngredients);
  }

  /// A scanning line moving up and down inside the frame: red laser for barcodes,
  /// brand green for the ingredients box.
  Widget _scanLine(Size frame) => AnimatedBuilder(
        animation: _anim,
        builder: (context, _) {
          final t = Curves.easeInOut.transform(_anim.value);
          return Stack(children: [
            Positioned(
              left: 12,
              right: 12,
              top: 10 + t * (frame.height - 26),
              child: Container(
                height: 2.5,
                decoration: BoxDecoration(
                  color: _photoMode ? const Color(0xFF5BE38B) : const Color(0xFFFF3B30),
                  borderRadius: BorderRadius.circular(2),
                  boxShadow: [
                    BoxShadow(
                        color: (_photoMode ? const Color(0xFF5BE38B) : const Color(0xFFFF3B30)).withValues(alpha: 0.7),
                        blurRadius: 8,
                        spreadRadius: 1)
                  ],
                ),
              ),
            ),
          ]);
        },
      );

  /// Three fading chevrons at the screen edge, pointing the way to swipe.
  Widget _edgeChevrons() => AnimatedBuilder(
        animation: _anim,
        builder: (context, _) {
          final t = _anim.value;
          final icon = _photoMode ? Icons.chevron_left_rounded : Icons.chevron_right_rounded;
          final row = [
            for (var i = 0; i < 3; i++)
              Opacity(
                opacity: (0.25 + 0.75 * ((t * 3 - i).clamp(0.0, 1.0))).clamp(0.0, 1.0) *
                    (_photoMode ? (0.4 + 0.2 * (2 - i)) : (0.4 + 0.2 * i)),
                child: Icon(icon, color: Colors.white, size: 26),
              ),
          ];
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 2, vertical: 10),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              for (final w in row) Transform.translate(offset: const Offset(0, 0), child: w),
            ]),
          );
        },
      );

  /// Pill with a nudging arrow showing which way to swipe for the other mode.
  Widget _swipeHint() => AnimatedBuilder(
        animation: _anim,
        builder: (context, _) {
          final dx = (Curves.easeInOut.transform(_anim.value) - 0.5) * 12;
          final toIngredients = !_photoMode;
          final arrow = Transform.translate(
            offset: Offset(toIngredients ? dx : -dx, 0),
            child: Icon(toIngredients ? Icons.arrow_forward_rounded : Icons.arrow_back_rounded,
                color: Colors.white, size: 20),
          );
          return Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 7),
            decoration: BoxDecoration(
              color: Colors.black.withValues(alpha: 0.45),
              borderRadius: BorderRadius.circular(20),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              if (!toIngredients) ...[arrow, const SizedBox(width: 6)],
              Text(toIngredients ? 'Swipe for Ingredients' : 'Swipe for Barcode',
                  style: const TextStyle(color: Colors.white, fontSize: 13.5, fontWeight: FontWeight.w600)),
              if (toIngredients) ...[const SizedBox(width: 6), arrow],
            ]),
          );
        },
      );

  void _say(String msg) {
    if (!mounted) return;
    ScaffoldMessenger.of(context)
      ..hideCurrentSnackBar()
      ..showSnackBar(SnackBar(content: Text(msg)));
  }

  @override
  Widget build(BuildContext context) {
    final missing = _missing;
    final screen = MediaQuery.of(context).size;
    // Ingredient mode: a big box (92% wide, 52% tall) so a whole ingredients list fits.
    final frame = widget.listQr
        ? const Size(240, 240)
        : (_photoMode ? Size(screen.width * 0.92, screen.height * 0.52) : const Size(280, 170));
    final (String? lead, String title, String hint) = widget.listQr
        ? ('Scan the', 'List QR Code', 'Point at the shared list\'s QR code.')
        : _checking != null
            ? ('Barcode $_checking', 'Checking…', 'One moment.')
            : _photoMode
                ? ('Take a picture of the', 'Ingredients', 'Fit the whole list in the frame.')
                : missing != null
                    ? ('Barcode $missing', 'Not Found', 'Tap Ingredient below to add it with a picture.')
                    : ('Scan the', 'Barcode', 'Line it up inside the frame.');

    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: Text(widget.listQr ? 'Scan List' : 'Scan'),
        actions: [
          IconButton(
            tooltip: 'Torch',
            icon: const Icon(Icons.flashlight_on_outlined),
            onPressed: () => _controller.toggleTorch(),
          ),
          IconButton(
            tooltip: 'Switch camera',
            icon: const Icon(Icons.cameraswitch_outlined),
            onPressed: () => _controller.switchCamera(),
          ),
        ],
      ),
      // Swipe anywhere on the camera to switch mode: right -> Ingredient, left -> Barcode.
      body: GestureDetector(
        behavior: HitTestBehavior.translucent,
        onHorizontalDragEnd: widget.listQr ? null : _onSwipe,
        child: Stack(
          fit: StackFit.expand,
          children: [
            MobileScanner(controller: _controller, onDetect: _onDetect),
            // Everything outside the frame is dimmed, so the frame is the focus.
            CameraDim(frame: frame),
            // Aiming frame
            Center(
              child: Container(
                width: frame.width,
                height: frame.height,
                decoration: BoxDecoration(
                  border: Border.all(color: missing != null ? cameraHighlight : Colors.white, width: 3),
                  borderRadius: BorderRadius.circular(20),
                ),
                child: _checking != null
                    ? const Center(child: CircularProgressIndicator(color: Colors.white))
                    : _scanLine(frame),
              ),
            ),
            // Swipe indication at the screen edge: animated chevrons on the side to swipe
            // towards (right edge in Barcode mode, left edge in Ingredient mode).
            if (!widget.listQr && _checking == null && !_taking)
              Positioned(
                top: 0,
                bottom: 0,
                left: _photoMode ? 4 : null,
                right: _photoMode ? null : 4,
                child: IgnorePointer(child: Center(child: _edgeChevrons())),
              ),
            // Swipe hint under the frame: "Swipe for Ingredients ->" / "<- Swipe for Barcode".
            if (!widget.listQr && _checking == null && !_taking)
              Positioned(
                left: 0,
                right: 0,
                // Under the barcode frame; inside the bottom of the tall ingredients frame.
                top: screen.height / 2 + frame.height / 2 + (_photoMode ? -44 : 14),
                child: Center(child: _swipeHint()),
              ),
            // What to do, at the top.
            Positioned(
              left: 16,
              right: 16,
              top: MediaQuery.of(context).padding.top + kToolbarHeight + 8,
              child: CameraBanner(lead: lead, title: title, hint: hint),
            ),
            // Bottom: in Ingredient mode the shutter (centred) with Gallery on its right,
            // then the Barcode | Ingredient toggle.
            if (!widget.listQr)
              Positioned(
                left: 10,
                right: 10,
                bottom: 20,
                child: SafeArea(
                  top: false,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    if (_photoMode) ...[
                      Row(children: [
                        Expanded(child: Align(alignment: Alignment.centerLeft, child: _flashButton())),
                        _shutter(),
                        Expanded(child: Align(alignment: Alignment.centerRight, child: _galleryButton())),
                      ]),
                      const SizedBox(height: 18),
                    ],
                    _modeToggle(missing != null),
                  ]),
                ),
              ),
          ],
        ),
      ),
    );
  }

  /// Barcode (left) | Ingredient (right): switches the mode on this same
  /// screen. The selected one is filled green. After a barcode wasn't found,
  /// Ingredient gets a yellow ring to show it's the next step.
  Widget _modeToggle(bool notFound) {
    final busy = _taking || _checking != null;
    // Two equal slots so the buttons line up evenly on every screen width.
    return Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Expanded(
        child: Center(
          child: _ModeButton(
            icon: Icons.qr_code_scanner_rounded,
            label: 'Barcode',
            selected: !_photoMode,
            onTap: busy ? null : () => setState(() => _photoMode = false),
          ),
        ),
      ),
      Expanded(
        child: Center(
          child: _ModeButton(
            icon: Icons.document_scanner_outlined,
            label: 'Ingredient',
            selected: _photoMode,
            highlight: notFound && !_photoMode,
            onTap: busy ? null : () => setState(() => _photoMode = true),
          ),
        ),
      ),
    ]);
  }

  /// The light is on (the Flash button left of the shutter, or the torch icon).
  bool get _flashOn => _controller.value.torchState == TorchState.on;

  /// Flash on / off button, left of the shutter in Ingredient mode. Follows the
  /// camera's real torch state; hidden when the phone has no torch.
  Widget _flashButton() => ValueListenableBuilder<MobileScannerState>(
        valueListenable: _controller,
        builder: (context, state, _) {
          if (state.torchState == TorchState.unavailable) return const SizedBox(width: 40);
          final on = state.torchState == TorchState.on;
          return Semantics(
            button: true,
            label: on ? 'Turn the flash off' : 'Turn the flash on',
            child: GestureDetector(
              onTap: _taking ? null : () => _controller.toggleTorch(),
              child: Column(mainAxisSize: MainAxisSize.min, children: [
                Container(
                  width: 40,
                  height: 40,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: on ? cameraHighlight : Colors.black.withValues(alpha: 0.25),
                    border: Border.all(color: Colors.white.withValues(alpha: 0.5), width: 1),
                  ),
                  child: Icon(on ? Icons.flash_on_rounded : Icons.flash_off_rounded,
                      color: on ? Colors.black : Colors.white, size: 18),
                ),
                const SizedBox(height: 4),
                Text(on ? 'Flash on' : 'Flash off', style: const TextStyle(color: Colors.white70, fontSize: 11)),
              ]),
            ),
          );
        },
      );

  /// Gallery button next to the shutter: a photo icon with a small + badge.
  Widget _galleryButton() {
    final busy = _taking || _checking != null;
    return Semantics(
      button: true,
      label: 'Add an ingredients photo from the gallery',
      child: GestureDetector(
        onTap: busy ? null : _fromGallery,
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
                  color: Colors.black.withValues(alpha: 0.25),
                  border: Border.all(color: Colors.white.withValues(alpha: 0.5), width: 1),
                ),
                child: const Icon(Icons.photo_library_outlined, color: Colors.white, size: 18),
              ),
              Positioned(
                right: -2,
                bottom: -2,
                child: Container(
                  width: 15,
                  height: 15,
                  decoration: BoxDecoration(
                    shape: BoxShape.circle,
                    color: const Color(0xFF1E9E4A),
                    border: Border.all(color: Colors.white, width: 1),
                  ),
                  child: const Icon(Icons.add_rounded, color: Colors.white, size: 10),
                ),
              ),
            ]),
          ),
          const SizedBox(height: 4),
          const Text('Gallery', style: TextStyle(color: Colors.white70, fontSize: 11)),
        ]),
      ),
    );
  }

  /// Ingredient mode: the camera button.
  Widget _shutter() => Semantics(
        button: true,
        label: 'Take a picture of the ingredients',
        child: GestureDetector(
          onTap: _taking ? null : _takeIngredientsPhoto,
          child: Container(
            width: 78,
            height: 78,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              border: Border.all(color: Colors.white, width: 5),
            ),
            padding: const EdgeInsets.all(5),
            child: Container(
              decoration: const BoxDecoration(shape: BoxShape.circle, color: Colors.white),
              child: _taking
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

/// One round button of the Barcode | Ingredient toggle, with its label under it.
class _ModeButton extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final bool highlight;
  final VoidCallback? onTap;
  const _ModeButton({
    required this.icon,
    required this.label,
    required this.selected,
    this.highlight = false,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final green = Theme.of(context).colorScheme.primary;
    return Semantics(
      button: true,
      selected: selected,
      label: '$label mode',
      child: GestureDetector(
        onTap: selected ? null : onTap,
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          AnimatedContainer(
            duration: const Duration(milliseconds: 200),
            width: 64,
            height: 64,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: selected ? green : Colors.white.withValues(alpha: 0.22),
              border: highlight ? Border.all(color: cameraHighlight, width: 3) : null,
            ),
            child: Icon(icon, color: Colors.white, size: 30),
          ),
          const SizedBox(height: 6),
          Text(label,
              style: TextStyle(
                  color: Colors.white, fontSize: 15, fontWeight: selected ? FontWeight.w800 : FontWeight.w500)),
        ]),
      ),
    );
  }
}
