import 'package:flutter/material.dart';
import 'package:mobile_scanner/mobile_scanner.dart';

/// Full-screen camera that returns the first barcode it reads. Also reads the QR
/// code of a shared ingredient list ("FSLIST:<code>"). With [listQr] it only
/// reads QR codes (used by Import list > Scan QR code).
class ScannerScreen extends StatefulWidget {
  final bool listQr;
  const ScannerScreen({super.key, this.listQr = false});

  /// Returned instead of a barcode when the user picks "No barcode? Use photos".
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
        title: Text(widget.listQr ? 'Scan list QR code' : 'Scan barcode'),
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
            bottom: 120,
            child: Text(
              widget.listQr ? 'Point at the QR code of a shared list' : 'Line the barcode up inside the frame',
              textAlign: TextAlign.center,
              style: TextStyle(color: Colors.white, fontSize: 16),
            ),
          ),
          if (!widget.listQr)
          Positioned(
            left: 24,
            right: 24,
            bottom: 40,
            child: Center(
              child: FilledButton.tonalIcon(
                onPressed: () {
                  _done = true;
                  Navigator.of(context).pop(ScannerScreen.usePhotos);
                },
                icon: const Icon(Icons.photo_camera_outlined),
                label: const Text('No barcode? Photograph the label'),
              ),
            ),
          ),
        ],
      ),
    );
  }
}
