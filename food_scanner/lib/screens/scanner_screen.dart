import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

import '../services/ocr.dart';

/// Full-screen camera that returns the first barcode it reads. Also reads the QR
/// code of a shared ingredient list ("FSLIST:<code>"). With [listQr] it only
/// reads QR codes (used by Import list > Scan QR code).
class ScannerScreen extends StatefulWidget {
  final bool listQr;
  const ScannerScreen({super.key, this.listQr = false});

  /// Returned instead of a barcode when the ingredients photo can't be taken
  /// here: the caller opens the Scan Ingredients camera instead.
  static const usePhotos = '__photos__';

  /// Prefix of the result when the user took the ingredients photo with the
  /// shutter on this screen: '__photo__:<file path>'.
  static const _photoPrefix = '__photo__:';

  /// The ingredients photo's file path when [result] is one, else null.
  static String? photoPath(String result) =>
      result.startsWith(_photoPrefix) ? result.substring(_photoPrefix.length) : null;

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

  /// Shutter: takes the ingredients photo right here. The barcode reader lets
  /// go of the camera, the photo camera takes one shot, and the screen returns
  /// it so Home opens the Your Ingredients page.
  Future<void> _takeIngredientsPhoto() async {
    if (_done || _taking) return;
    if (!Ocr.available) {
      _done = true;
      Navigator.of(context).pop(ScannerScreen.usePhotos);
      return;
    }
    setState(() => _taking = true);
    _done = true; // ignore barcodes from here on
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
      if (mounted) Navigator.of(context).pop('${ScannerScreen._photoPrefix}${file.path}');
    } catch (_) {
      // Couldn't take it here: fall back to the Scan Ingredients camera.
      if (mounted) Navigator.of(context).pop(ScannerScreen.usePhotos);
    } finally {
      await cam?.dispose();
    }
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _onDetect(BarcodeCapture capture) {
    if (_done) return;
    for (final b in capture.barcodes) {
      final v = b.rawValue;
      if (v != null && v.isNotEmpty) {
        _done = true;
        Navigator.of(context).pop(v);
        return;
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.black,
      extendBodyBehindAppBar: true,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        foregroundColor: Colors.white,
        title: Text(widget.listQr ? 'Scan List QR Code' : 'Scan Barcode or Ingredients'),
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
              width: widget.listQr ? 240 : 280,
              height: widget.listQr ? 240 : 170,
              decoration: BoxDecoration(
                border: Border.all(color: Colors.white, width: 3),
                borderRadius: BorderRadius.circular(20),
              ),
            ),
          ),
          if (widget.listQr)
            const Positioned(
              left: 24,
              right: 24,
              bottom: 60,
              child: Text(
                'Point at the QR code of a shared list',
                textAlign: TextAlign.center,
                style: TextStyle(color: Colors.white, fontSize: 16),
              ),
            )
          else ...[
            // What to do, above the frame.
            LayoutBuilder(builder: (context, box) {
              const frameH = 170.0;
              return Stack(children: [
                Positioned(
                  left: 24,
                  right: 24,
                  bottom: box.maxHeight / 2 + frameH / 2 + 14,
                  child: Container(
                    padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: 0.55),
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Text(
                      'Line the barcode up inside the frame.\n'
                      'No barcode? Point at the ingredients and tap the button below.',
                      textAlign: TextAlign.center,
                      style: TextStyle(color: Colors.white, fontSize: 15, height: 1.3),
                    ),
                  ),
                ),
              ]);
            }),
            // Shutter: take the ingredients photo on this same screen.
            Positioned(
              left: 0,
              right: 0,
              bottom: 28,
              child: SafeArea(
                top: false,
                child: Column(mainAxisSize: MainAxisSize.min, children: [
                  Semantics(
                    button: true,
                    label: 'Take a photo of the ingredients',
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
                              : const Icon(Icons.photo_camera_rounded, color: Colors.black87, size: 30),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    _taking ? 'Taking photo…' : 'Photo of Ingredients',
                    style: const TextStyle(color: Colors.white, fontSize: 15, fontWeight: FontWeight.w700),
                  ),
                ]),
              ),
            ),
          ],
        ],
      ),
    );
  }
}
