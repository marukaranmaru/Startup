import 'dart:math';

import 'package:flutter/foundation.dart';
import 'package:image_picker/image_picker.dart' show XFile;
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';

/// Saves every photo check (the No barcode flow, or a barcode scan that found
/// nothing) to Supabase as a product submission for admins to review: the photos
/// (ingredients, nutrition facts, product) go to the private `label-photos` Storage
/// bucket, under `<user id or guest>/<timestamp>/`, and the text read from them plus
/// what the user checked goes to the `product_submissions` table (status pending).
/// Guests too. Runs in the background and never throws, so the result never waits.
class ProductSubmission {
  static SupabaseClient get _db => Supabase.instance.client;

  /// Saves the submission (photos uploaded, then one row). [ref] is a random code
  /// that lets [setName] fill in the product name later. Completes when saved.
  static Future<void> save({
    String? ref,
    String? ingredientsPhoto,
    String? nutritionPhoto,
    String? productPhoto,
    String? ingredientsRawText,
    String? nutritionRawText,
    required String ingredientsText,
    required String containsText,
    required String productName,
    String? barcode,
    Map<String, double>? nutrition,
    bool? nutritionPer100g,
    double? servingGrams,
  }) {
    if (!AppConfig.hasSupabase || AppConfig.demo || kIsWeb) return Future.value();
    return () async {
      try {
        final userId = _db.auth.currentUser?.id;
        final folder = '${userId ?? 'guest'}/${DateTime.now().toUtc().millisecondsSinceEpoch}';

        Future<String?> upload(String? path, String name) async {
          if (path == null || path.isEmpty) return null;
          try {
            final dot = path.lastIndexOf('.');
            final ext = dot < 0 ? 'jpg' : path.substring(dot + 1).toLowerCase();
            final key = '$folder/$name.$ext';
            final bytes = await XFile(path).readAsBytes();
            await _db.storage.from('label-photos').uploadBinary(key, bytes,
                fileOptions: FileOptions(contentType: ext == 'png' ? 'image/png' : 'image/jpeg'));
            return key;
          } catch (e) {
            debugPrint('Label photo upload failed ($name): $e');
            return null;
          }
        }

        final photos = await Future.wait([
          upload(ingredientsPhoto, 'ingredients'),
          upload(nutritionPhoto, 'nutrition'),
          upload(productPhoto, 'product'),
        ]);
        await _db.from('product_submissions').insert({
          'user_id': userId,
          'barcode': (barcode ?? '').trim().isEmpty ? null : barcode!.trim(),
          'product_name': productName.trim().isEmpty ? null : productName.trim(),
          'ingredients_photo': photos[0],
          'nutrition_photo': photos[1],
          'product_photo': photos[2],
          'ingredients_raw_text': ingredientsRawText,
          'ingredients_text': ingredientsText,
          'contains_text': containsText.isEmpty ? null : containsText,
          'nutrition_raw_text': nutritionRawText,
          'nutrition': nutrition,
          'nutrition_per_100g': nutritionPer100g,
          'serving_grams': servingGrams,
          if (ref != null) 'client_ref': ref,
        });
      } catch (e) {
        debugPrint('Product submission save failed: $e');
      }
    }();
  }

  /// A random code for [save] / [setName].
  static String newRef() {
    final r = Random.secure();
    return List.generate(32, (_) => r.nextInt(16).toRadixString(16)).join();
  }

  /// Sets the product name on the submission saved with [ref], once [saved] is done
  /// (the name can be typed while the photos are still uploading).
  static Future<void> setName(String ref, Future<void> saved, String name) async {
    if (!AppConfig.hasSupabase || AppConfig.demo || kIsWeb) return;
    try {
      await saved;
      await _db.rpc('set_submission_name', params: {'p_ref': ref, 'p_name': name});
    } catch (e) {
      debugPrint('Saving the product name failed: $e');
    }
  }
}
