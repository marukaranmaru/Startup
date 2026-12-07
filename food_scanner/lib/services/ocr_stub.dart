class Ocr {
  static const available = false;

  static Future<String> read(String path) async =>
      throw UnsupportedError('Reading text from photos works in the Android app only.');
}
