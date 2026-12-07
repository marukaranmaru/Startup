/// Reads the text in a photo, on the phone (Google ML Kit, free, works offline).
/// The web build (used for screenshots) gets a stub, since ML Kit is mobile only.
export 'ocr_mlkit.dart' if (dart.library.js_interop) 'ocr_stub.dart';
