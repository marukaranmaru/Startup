# ML Kit text recognition ships optional models for other scripts (Chinese,
# Devanagari, Japanese, Korean). The app uses Latin only, so let R8 ignore the
# missing ones instead of failing the release build.
-dontwarn com.google.mlkit.vision.text.chinese.**
-dontwarn com.google.mlkit.vision.text.devanagari.**
-dontwarn com.google.mlkit.vision.text.japanese.**
-dontwarn com.google.mlkit.vision.text.korean.**
