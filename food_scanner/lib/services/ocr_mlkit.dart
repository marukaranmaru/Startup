import 'package:google_mlkit_text_recognition/google_mlkit_text_recognition.dart';

class Ocr {
  static const available = true;

  /// All the text ML Kit finds in the image at [path], line by line.
  static Future<String> read(String path) async {
    final recognizer = TextRecognizer(script: TextRecognitionScript.latin);
    try {
      final result = await recognizer.processImage(InputImage.fromFilePath(path));
      return result.text;
    } finally {
      await recognizer.close();
    }
  }
}
