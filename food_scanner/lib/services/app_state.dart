import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import '../models/product.dart';
import 'demo_data.dart';
import 'scoring.dart';

/// Who is using the app, their profile, and their scan history.
///
/// Signed in (Supabase): history and profile are saved to the cloud.
/// Guest: history is kept only while the app is open; nothing is saved.
class AppState extends ChangeNotifier {
  AppState._();
  static final AppState I = AppState._();

  bool guest = false;
  String? userId;
  String? email;
  String fullName = '';
  Set<String> prefs = {};
  List<ScanEntry> history = [];

  bool get signedIn => userId != null;
  bool get canSaveHistory => signedIn;

  SupabaseClient get _db => Supabase.instance.client;

  /// Called once at start-up: restores a saved Supabase session if there is one.
  Future<void> restore() async {
    if (AppConfig.demo || !AppConfig.hasSupabase) return;
    final user = _db.auth.currentUser;
    if (user != null) await _loadUser(user);
  }

  Future<void> _loadUser(User user) async {
    userId = user.id;
    email = user.email;
    guest = false;
    try {
      final profile = await _db.from('profiles').select().eq('id', user.id).maybeSingle();
      if (profile != null) {
        fullName = (profile['full_name'] ?? '').toString();
        prefs = ((profile['diet_prefs'] as List?) ?? []).map((e) => e.toString()).toSet();
      }
      final rows = await _db
          .from('scans')
          .select()
          .eq('user_id', user.id)
          .order('scanned_at', ascending: false)
          .limit(200);
      history = rows.map<ScanEntry>((r) => ScanEntry.fromRow(r)).toList();
    } catch (e) {
      debugPrint('Profile/history load failed: $e');
    }
    notifyListeners();
  }

  void continueAsGuest() {
    guest = true;
    userId = null;
    email = null;
    fullName = '';
    prefs = {};
    history = [];
    notifyListeners();
  }

  /// Returns null on success, or a message to show.
  Future<String?> signIn(String mail, String password) async {
    if (AppConfig.demo) {
      _demoUser(mail);
      return null;
    }
    if (!AppConfig.hasSupabase) return 'Login is not set up yet (no Supabase keys in this build).';
    try {
      final res = await _db.auth.signInWithPassword(email: mail, password: password);
      if (res.user == null) return 'Sign-in failed.';
      await _loadUser(res.user!);
      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (e) {
      return 'Sign-in failed: $e';
    }
  }

  /// Returns null when signed in straight away, 'CHECK_EMAIL' when Supabase sent a
  /// confirmation email, or an error message.
  Future<String?> signUp(String name, String mail, String password) async {
    if (AppConfig.demo) {
      _demoUser(mail, name: name);
      return null;
    }
    if (!AppConfig.hasSupabase) return 'Login is not set up yet (no Supabase keys in this build).';
    try {
      final res = await _db.auth.signUp(
        email: mail,
        password: password,
        data: {'full_name': name},
      );
      if (res.session == null) return 'CHECK_EMAIL';
      fullName = name;
      await _loadUser(res.user!);
      await saveProfile(name, prefs);
      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (e) {
      return 'Sign-up failed: $e';
    }
  }

  Future<void> signOut() async {
    if (AppConfig.hasSupabase && signedIn) {
      try {
        await _db.auth.signOut();
      } catch (_) {}
    }
    userId = null;
    email = null;
    fullName = '';
    prefs = {};
    history = [];
    guest = false;
    notifyListeners();
  }

  Future<void> saveProfile(String name, Set<String> newPrefs) async {
    fullName = name;
    prefs = newPrefs;
    notifyListeners();
    if (AppConfig.hasSupabase && signedIn) {
      await _db.from('profiles').upsert({
        'id': userId,
        'full_name': name,
        'diet_prefs': newPrefs.toList(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    }
  }

  /// Saves the scanned product to the shared product catalogue (guests too).
  /// Fire-and-forget: one small background call, the screen never waits for it.
  Future<void> recordProduct(Product p, int score) async {
    if (!AppConfig.hasSupabase || p.raw.isEmpty || p.code.isEmpty) return;
    try {
      await _db.rpc('record_product_scan',
          params: {
        'p_barcode': p.code,
        'p_data': p.raw,
        'p_score': score,
        'p_ingredients': p.ingredientList,
      });
    } catch (err) {
      debugPrint('Saving product to catalogue failed: $err');
    }
  }

  Future<void> addScan(ScanEntry e) async {
    history.removeWhere((h) => h.barcode == e.barcode);
    history.insert(0, e);
    notifyListeners();
    if (AppConfig.hasSupabase && signedIn) {
      try {
        await _db.from('scans').insert(e.toRow(userId!));
      } catch (err) {
        debugPrint('Saving scan failed: $err');
      }
    }
  }

  Future<void> clearHistory() async {
    history = [];
    notifyListeners();
    if (AppConfig.hasSupabase && signedIn) {
      await _db.from('scans').delete().eq('user_id', userId!);
    }
  }

  // ---- demo mode ----
  void _demoUser(String mail, {String? name}) {
    guest = false;
    userId = 'demo-user';
    email = mail.isEmpty ? 'karan@example.com' : mail;
    fullName = name ?? 'Karan';
    prefs = {'vegetarian', 'palm_oil_free'};
    final now = DateTime.now();
    const codes = ['0000000000017', '0000000000055', '0000000000048', '0000000000031', '0000000000062'];
    const ago = [Duration(minutes: 5), Duration(hours: 2), Duration(days: 1), Duration(days: 2), Duration(days: 3)];
    history = [
      for (var i = 0; i < codes.length; i++)
        () {
          final p = DemoData.product(codes[i])!;
          return ScanEntry(
            barcode: p.code,
            productName: p.name,
            brand: p.brand,
            score: scoreProduct(p).score,
            scannedAt: now.subtract(ago[i]),
          );
        }(),
    ];
    notifyListeners();
  }
}
