import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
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

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: Colors.black.withValues(alpha: 0.6),
        borderRadius: BorderRadius.circular(14),
      ),
      child: Column(mainAxisSize: MainAxisSize.min, children: [
        if (lead != null)
          Text(lead!,
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white70, fontSize: 15, fontWeight: FontWeight.w600)),
        Text(title,
            textAlign: TextAlign.center,
            style: const TextStyle(
                color: Colors.white, fontSize: 32, fontWeight: FontWeight.w900, height: 1.15, letterSpacing: 0.3)),
        const SizedBox(height: 4),
        Text(hint,
            textAlign: TextAlign.center,
            style: const TextStyle(color: Colors.white70, fontSize: 14)),
      ]),
    );
  }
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
  const ScannerScreen({super.key, this.listQr = false});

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

class _ScannerScreenState extends State<ScannerScreen> {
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
  /// Photo mode: the user tapped "No Barcode? Take a Picture". Barcodes are
  /// ignored and the camera button is shown, on this same screen.
  bool _photoMode = false;

  @override
  void dispose() {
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
        await cam.setFlashMode(FlashMode.off);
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

  @override
  Widget build(BuildContext context) {
    final missing = _missing;
    final (String? lead, String title, String hint) = widget.listQr
        ? ('Scan the', 'List QR Code', 'Point at the shared list\'s QR code.')
        : _checking != null
            ? ('Barcode $_checking', 'Checking…', 'One moment.')
            : _photoMode
                ? ('Take a picture of the', 'Ingredients', 'Fit the whole list in the frame.')
                : missing != null
                    ? ('Barcode $missing', 'Not Found', 'Add it with a picture of the Ingredients.')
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
      body: Stack(
        fit: StackFit.expand,
        children: [
          MobileScanner(controller: _controller, onDetect: _onDetect),
          // Aiming frame
          Center(
            child: Container(
              width: widget.listQr ? 240 : (_photoMode ? 320 : 280),
              height: widget.listQr ? 240 : (_photoMode ? 300 : 170),
              decoration: BoxDecoration(
                border: Border.all(color: missing != null ? cameraHighlight : Colors.white, width: 3),
                borderRadius: BorderRadius.circular(20),
              ),
              child: _checking != null
                  ? const Center(child: CircularProgressIndicator(color: Colors.white))
                  : null,
            ),
          ),
          // What to do, at the top.
          Positioned(
            left: 16,
            right: 16,
            top: MediaQuery.of(context).padding.top + kToolbarHeight + 8,
            child: CameraBanner(lead: lead, title: title, hint: hint),
          ),
          // Barcode mode: a "No Barcode? Take a Picture" button. Photo mode: the
          // camera button, with a way back to barcode scanning.
          if (!widget.listQr)
            Positioned(
              left: 24,
              right: 24,
              bottom: 28,
              child: SafeArea(
                top: false,
                child: _photoMode ? _shutter() : _noBarcodeButton(missing != null),
              ),
            ),
        ],
      ),
    );
  }

  /// "No Barcode? Take a Picture" (or, after a barcode wasn't found, "Take a
  /// Picture of Ingredients"): switches this screen to photo mode.
  Widget _noBarcodeButton(bool notFound) => FilledButton.icon(
        style: FilledButton.styleFrom(
          backgroundColor: notFound ? cameraHighlight : Colors.white,
          foregroundColor: Colors.black,
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 16),
          textStyle: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800),
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        ),
        onPressed: _checking != null ? null : () => setState(() => _photoMode = true),
        icon: const Icon(Icons.photo_camera_rounded, size: 24),
        label: Text(notFound ? 'Take a Picture of Ingredients' : 'No Barcode? Take a Picture'),
      );

  /// Photo mode: the camera button, and Scan barcode to go back.
  Widget _shutter() => Column(mainAxisSize: MainAxisSize.min, children: [
        Semantics(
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
        ),
        const SizedBox(height: 4),
        TextButton.icon(
          style: TextButton.styleFrom(foregroundColor: Colors.white),
          onPressed: _taking ? null : () => setState(() => _photoMode = false),
          icon: const Icon(Icons.qr_code_scanner_rounded),
          label: const Text('Scan barcode instead'),
        ),
      ]);
}
