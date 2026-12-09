import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Full-screen camera that returns the first barcode it reads. Also reads the QR
/// code of a shared ingredient list ("FSLIST:<code>"). With [listQr] it only
/// reads QR codes (used by Import list > Scan QR code).
class ScannerScreen extends StatefulWidget {
  final bool listQr;
  const ScannerScreen({super.key, this.listQr = false});

  /// Returned instead of a barcode when the user picks "No barcode? Take a picture".
  static const usePhotos = '__photos__';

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
        title: Text(widget.listQr ? 'Scan List QR Code' : 'Scan Barcode'),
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
          Positioned(
            left: 24,
            right: 24,
            bottom: 60,
            child: Text(
              widget.listQr ? 'Point at the QR code of a shared list' : 'Line the barcode up inside the frame',
              textAlign: TextAlign.center,
              style: const TextStyle(color: Colors.white, fontSize: 16),
            ),
          ),
          // No barcode? Sits right above the barcode frame, same width and the
          // same white outline, so it's seen while lining up a barcode.
          if (!widget.listQr)
            LayoutBuilder(builder: (context, box) {
              const frameW = 280.0, frameH = 170.0;
              return Stack(children: [
                Positioned(
                  left: (box.maxWidth - frameW) / 2,
                  width: frameW,
                  bottom: box.maxHeight / 2 + frameH / 2 + 14,
                  child: OutlinedButton.icon(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: Colors.white,
                      backgroundColor: Colors.black.withValues(alpha: 0.35),
                      side: const BorderSide(color: Colors.white, width: 2),
                      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                      textStyle: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                    ),
                    onPressed: () {
                      _done = true;
                      Navigator.of(context).pop(ScannerScreen.usePhotos);
                    },
                    icon: const Icon(Icons.photo_camera_outlined, size: 22),
                    label: const Text('No Barcode? Take a Photo of Ingredients'),
                  ),
                ),
              ]);
            }),
        ],
      ),
    );
  }
}
