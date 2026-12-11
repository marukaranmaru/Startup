import 'dart:async';
import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart' show ThemeMode;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import '../models/product.dart';
import 'additives.dart';
import 'demo_data.dart';
import 'ingredient_filters.dart';
import 'notifications.dart';
import 'scoring.dart';

/// Who is using the app, their profile, and their scan history.
///
/// Signed in (Supabase): history and profile are saved to the cloud.
/// Guest: history and diet preferences are kept on the phone (shared_preferences),
/// so they survive closing the app. Signing in moves the guest history into the account.
class AppState extends ChangeNotifier {
  AppState._();
  static final AppState I = AppState._();

  bool guest = false;
  String? userId;
  String? email;
  String fullName = '';
  String firstName = '';
  String lastName = '';
  String phone = '';
  /// True once the user saved or skipped "Finish your profile" (profiles.profile_prompted_at).
  bool profilePrompted = false;
  /// The signed-in email is in the `admins` table (checked by the database, not the app).
  bool isAdmin = false;

  /// Show "Finish your profile": always when a first or last name is missing,
  /// and once (until saved or skipped) when there's no phone number yet, e.g. a
  /// first Google sign-in, so users can add the optional phone number.
  bool get needsProfile =>
      signedIn &&
      !AppConfig.demo &&
      (firstName.trim().isEmpty || lastName.trim().isEmpty || (phone.trim().isEmpty && !profilePrompted));

  /// Splits "Karan Maru" into first and last name.
  static (String, String) splitName(String full) {
    final parts = full.trim().split(RegExp(r'\s+')).where((p) => p.isNotEmpty).toList();
    if (parts.isEmpty) return ('', '');
    return (parts.first, parts.skip(1).join(' '));
  }
  Set<String> prefs = {};
  List<ScanEntry> history = [];

  /// Favourite products, newest first (scannedAt = when it was added).
  List<ScanEntry> favorites = [];
  bool isFavorite(String barcode) => favorites.any((f) => f.barcode == barcode);

  /// The user's own ingredient lists (Non-veg, Egg, Dairy, Veg and any they add).
  List<IngredientFilter> filters = IngredientFilters.defaults();

  /// The user's own concern level for additives they changed ("e332" -> high).
  /// These win over the app's levels.
  Map<String, Risk> additiveLevels = {};

  static Map<String, Risk> _decodeLevels(dynamic raw) {
    try {
      final data = raw is String ? jsonDecode(raw) : raw;
      if (data is! Map) return {};
      return {
        for (final e in data.entries)
          if (RiskText.parse(e.value?.toString()) != null) e.key.toString(): RiskText.parse(e.value.toString())!,
      };
    } catch (_) {
      return {};
    }
  }

  static Map<String, String> _levelsJson(Map<String, Risk> m) => {for (final e in m.entries) e.key: e.value.name};

  bool get signedIn => userId != null;
  bool get canSaveHistory => signedIn;

  SupabaseClient get _db => Supabase.instance.client;

  // ---- on-phone storage for guests ----
  static const _kGuestMode = 'guest_mode';
  static const _kGuestHistory = 'guest_history';
  static const _kGuestFavorites = 'guest_favorites';
  static const _kGuestPrefs = 'guest_prefs';
  static const _kGuestFilters = 'guest_filters';
  static const _kGuestAdditives = 'guest_additive_levels';
  static const _maxHistory = 200;
  static const _kThemeMode = 'theme_mode';
  SharedPreferences? _local;

  /// Light, dark or follow the phone. Picked on the Profile screen; saved on this phone.
  /// Default: light (how the app always looked).
  ThemeMode themeMode = ThemeMode.light;

  Future<void> setThemeMode(ThemeMode mode) async {
    themeMode = mode;
    notifyListeners();
    await (await _store())?.setString(_kThemeMode, mode.name);
  }

  Future<void> _restoreThemeMode() async {
    final saved = (await _store())?.getString(_kThemeMode);
    themeMode = ThemeMode.values.firstWhere((m) => m.name == saved, orElse: () => ThemeMode.light);
  }

  Future<SharedPreferences?> _store() async {
    try {
      return _local ??= await SharedPreferences.getInstance();
    } catch (e) {
      debugPrint('Phone storage unavailable: $e');
      return null;
    }
  }

  Future<List<ScanEntry>> _readGuestHistory() async {
    final raw = (await _store())?.getString(_kGuestHistory);
    if (raw == null || raw.isEmpty) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => ScanEntry.fromRow(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _writeGuestHistory() async {
    await (await _store())
        ?.setString(_kGuestHistory, jsonEncode(history.map((e) => e.toJson()).toList()));
  }

  Future<void> _setGuestMode(bool on) async => (await _store())?.setBool(_kGuestMode, on);

  /// After signing in: copy scans made as a guest into the account, then clear them from the phone.
  Future<void> _mergeGuestHistory() async {
    final local = await _readGuestHistory();
    if (local.isEmpty || !signedIn) return;
    final known = history.map((h) => h.barcode).toSet();
    final fresh = local.where((e) => !known.contains(e.barcode)).toList();
    try {
      if (fresh.isNotEmpty) {
        await _db.from('scans').insert(fresh.map((e) => e.toRow(userId!)).toList());
      }
      await (await _store())?.remove(_kGuestHistory);
      history = [...history, ...fresh]..sort((a, b) => b.scannedAt.compareTo(a.scannedAt));
      notifyListeners();
    } catch (e) {
      debugPrint('Moving guest history into the account failed: $e');
    }
  }

  // ---- Google sign-in ----
  /// Where Google/Supabase send the user back; must match the intent filter in
  /// AndroidManifest.xml and be listed under Supabase > Authentication > URL Configuration.
  static const googleRedirect = 'com.karanmaru.foodscanner://login-callback';
  bool _googlePending = false;
  StreamSubscription<AuthState>? _authSub;

  /// Called when a Google sign-in completes (the app is reopened by the redirect),
  /// so the UI can go to Home. Set by main.dart.
  void Function()? onExternalSignIn;

  /// Called when a Forgot password link reopens the app, so the UI can ask for
  /// the new password. Set by main.dart.
  void Function()? onPasswordRecovery;

  /// Sets a new password for the signed-in user. Null when done, else a message.
  Future<String?> setPassword(String password) async {
    try {
      await _db.auth.updateUser(UserAttributes(password: password));
      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (e) {
      return 'Could not change the password: $e';
    }
  }

  void _listenForAuth() {
    if (_authSub != null || !AppConfig.hasSupabase) return;
    _authSub = _db.auth.onAuthStateChange.listen((data) async {
      final user = data.session?.user;
      // Forgot password: the emailed link reopens the app signed in for a reset.
      if (data.event == AuthChangeEvent.passwordRecovery && user != null) {
        await _loadUser(user);
        await _setGuestMode(false);
        onPasswordRecovery?.call();
        return;
      }
      if (data.event != AuthChangeEvent.signedIn || user == null || !_googlePending) return;
      _googlePending = false;
      await _loadUser(user);
      await _setGuestMode(false);
      await _mergeGuestHistory();
      onExternalSignIn?.call();
    });
  }

  /// Opens Google sign-in in the browser. Returns an error message, or null when the
  /// browser opened (the sign-in finishes when Google sends the user back to the app).
  Future<String?> signInWithGoogle() async {
    if (AppConfig.demo) {
      _demoUser('karan@gmail.com');
      onExternalSignIn?.call();
      return null;
    }
    if (!AppConfig.hasSupabase) return 'Login is not set up yet (no Supabase keys in this build).';
    _listenForAuth();
    try {
      _googlePending = true;
      final opened = await _db.auth.signInWithOAuth(
        OAuthProvider.google,
        redirectTo: googleRedirect,
        authScreenLaunchMode: LaunchMode.externalApplication,
      );
      if (!opened) {
        _googlePending = false;
        return 'Could not open Google sign-in.';
      }
      return null;
    } on AuthException catch (e) {
      _googlePending = false;
      return e.message.contains('provider is not enabled')
          ? 'Google sign-in is not switched on in Supabase yet.'
          : e.message;
    } catch (e) {
      _googlePending = false;
      return 'Google sign-in failed: $e';
    }
  }

  /// Called once at start-up: restores a saved Supabase session if there is one.
  /// Otherwise, if the phone was last used as a guest, reopens guest mode with its history.
  Future<void> restore() async {
    if (AppConfig.demo) {
      // Demo/screenshot builds: ?theme=dark shows the dark theme.
      if (Uri.base.queryParameters['theme'] == 'dark') themeMode = ThemeMode.dark;
      return;
    }
    await _restoreThemeMode();
    if (AppConfig.hasSupabase) {
      _listenForAuth();
      final user = _db.auth.currentUser;
      if (user != null) {
        await _loadUser(user);
        return;
      }
    }
    final local = await _store();
    if (local?.getBool(_kGuestMode) ?? false) {
      guest = true;
      history = await _readGuestHistory();
      favorites = await _readGuestFavorites();
      prefs = (local?.getStringList(_kGuestPrefs) ?? const <String>[]).toSet();
      filters = IngredientFilters.decode(local?.getString(_kGuestFilters)) ?? IngredientFilters.defaults();
      additiveLevels = _decodeLevels(local?.getString(_kGuestAdditives));
      notifyListeners();
    }
  }

  Future<void> _loadUser(User user) async {
    userId = user.id;
    email = user.email;
    guest = false;
    try {
      final profile = await _db.from('profiles').select().eq('id', user.id).maybeSingle();
      if (profile != null) {
        fullName = (profile['full_name'] ?? '').toString();
        final (f, l) = splitName(fullName);
        firstName = (profile['first_name'] ?? '').toString();
        lastName = (profile['last_name'] ?? '').toString();
        if (firstName.isEmpty && lastName.isEmpty) {
          firstName = f;
          lastName = l;
        }
        phone = (profile['phone'] ?? '').toString();
        profilePrompted = profile['profile_prompted_at'] != null;
        prefs = ((profile['diet_prefs'] as List?) ?? []).map((e) => e.toString()).toSet();
      }
      try {
        isAdmin = (await _db.rpc('is_admin')) == true;
      } catch (_) {
        isAdmin = false;
      }
      final savedLevels = _decodeLevels(profile?['additive_levels']);
      if (savedLevels.isNotEmpty) {
        additiveLevels = savedLevels;
      } else if (additiveLevels.isNotEmpty) {
        await _db.from('profiles').upsert({'id': user.id, 'additive_levels': _levelsJson(additiveLevels)});
      }
      final saved = IngredientFilters.decode(profile?['ingredient_filters']);
      if (saved != null) {
        filters = saved;
      } else if (IngredientFilters.encode(filters) != IngredientFilters.encode(IngredientFilters.defaults())) {
        // First sign-in after changing the lists as a guest: keep those changes.
        await _db.from('profiles').upsert({'id': user.id, 'ingredient_filters': jsonDecode(IngredientFilters.encode(filters))});
      }
      final rows = await _db
          .from('scans')
          .select()
          .eq('user_id', user.id)
          .order('scanned_at', ascending: false)
          .limit(200);
      // One entry per product, the latest scan (rows come newest first).
      final seen = <String>{};
      history = [
        for (final e in rows.map<ScanEntry>((r) => ScanEntry.fromRow(r)))
          if (seen.add(e.barcode)) e
      ];
    } catch (e) {
      debugPrint('Profile/history load failed: $e');
    }
    await _loadFavorites(user.id);
    notifyListeners();
  }

  void continueAsGuest() {
    guest = true;
    userId = null;
    email = null;
    fullName = '';
    firstName = '';
    lastName = '';
    phone = '';
    isAdmin = false;
    prefs = {};
    history = [];
    favorites = [];
    notifyListeners();
    if (AppConfig.demo) return;
    () async {
      await _setGuestMode(true);
      history = await _readGuestHistory();
      favorites = await _readGuestFavorites();
      final local = await _store();
      prefs = (local?.getStringList(_kGuestPrefs) ?? const <String>[]).toSet();
      filters = IngredientFilters.decode(local?.getString(_kGuestFilters)) ?? IngredientFilters.defaults();
      additiveLevels = _decodeLevels(local?.getString(_kGuestAdditives));
      notifyListeners();
    }();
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
      await _setGuestMode(false);
      await _mergeGuestHistory();
      return null;
    } on AuthException catch (e) {
      return signInMessage(e);
    } catch (e) {
      return 'Sign-in failed: $e';
    }
  }

  /// Returns null when signed in straight away, 'CHECK_EMAIL' when Supabase sent a
  /// confirmation email, or an error message.
  Future<String?> signUp(String first, String last, String mail, String phoneNumber, String password) async {
    final name = '$first $last'.trim();
    if (AppConfig.demo) {
      _demoUser(mail, name: name);
      phone = phoneNumber;
      return null;
    }
    if (!AppConfig.hasSupabase) return 'Login is not set up yet (no Supabase keys in this build).';
    try {
      final res = await _db.auth.signUp(
        email: mail,
        password: password,
        data: {'full_name': name, 'first_name': first, 'last_name': last, 'phone': phoneNumber},
      );
      // Supabase doesn't say an email is taken: it returns a user with no
      // identities and no session (and makes no password). Say so, instead of
      // "check your email" followed by a sign-in that can't work.
      if (res.session == null && (res.user?.identities?.isEmpty ?? false)) return 'EMAIL_TAKEN';
      if (res.session == null) return 'CHECK_EMAIL';
      await _loadUser(res.user!);
      await saveContact(first, last, phoneNumber);
      await _setGuestMode(false);
      await _mergeGuestHistory();
      welcome();
      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (e) {
      return 'Sign-up failed: $e';
    }
  }

  /// Plain-English sign-in errors (Supabase's own wording is short and vague).
  static String signInMessage(AuthException e) {
    final m = e.message.toLowerCase();
    if (e.code == 'email_not_confirmed' || m.contains('not confirmed')) {
      return 'EMAIL_NOT_CONFIRMED';
    }
    if (e.code == 'invalid_credentials' || m.contains('invalid login')) {
      return 'Wrong email or password. If you made this account with Google, use '
          'Continue with Google, or tap Forgot password? to set a password.';
    }
    return e.message;
  }

  /// Sends the sign-up confirmation email again. Null when sent, else a message.
  Future<String?> resendConfirmation(String mail) async {
    if (!AppConfig.hasSupabase || AppConfig.demo) return null;
    try {
      await _db.auth.resend(type: OtpType.signup, email: mail);
      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (e) {
      return 'Could not send the email: $e';
    }
  }

  /// Emails a password reset link (also sets a first password on an account
  /// made with Google). Null when sent, else a message.
  Future<String?> sendPasswordReset(String mail) async {
    if (!AppConfig.hasSupabase || AppConfig.demo) return null;
    try {
      await _db.auth.resetPasswordForEmail(mail, redirectTo: googleRedirect);
      return null;
    } on AuthException catch (e) {
      return e.message;
    } catch (e) {
      return 'Could not send the email: $e';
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
    firstName = '';
    lastName = '';
    phone = '';
    isAdmin = false;
    prefs = {};
    history = [];
    favorites = [];
    filters = IngredientFilters.defaults();
    additiveLevels = {};
    guest = false;
    notifyListeners();
    await _setGuestMode(false);
  }

  /// Welcome after signing up (or after a Google user saves or skips Finish your profile):
  /// a notification on the phone, plus a one-time welcome email sent by the
  /// `welcome-email` Supabase function. Runs in the background; never throws.
  void welcome() {
    if (!signedIn) return;
    Notifications.showWelcome(firstName);
    if (!AppConfig.hasSupabase || AppConfig.demo) return;
    () async {
      try {
        final res = await _db.functions.invoke('welcome-email');
        debugPrint('Welcome email: ${res.data}');
      } catch (e) {
        debugPrint('Welcome email failed: $e');
      }
    }();
  }

  /// Saves first name, last name and phone number (may be empty: it's optional) to the user's profile.
  Future<void> saveContact(String first, String last, String phoneNumber) async {
    firstName = first.trim();
    lastName = last.trim();
    fullName = '$firstName $lastName'.trim();
    phone = phoneNumber.trim();
    profilePrompted = true;
    notifyListeners();
    if (AppConfig.hasSupabase && signedIn && !AppConfig.demo) {
      await _db.from('profiles').upsert({
        'id': userId,
        'first_name': firstName,
        'last_name': lastName,
        'full_name': fullName,
        'email': email,
        'phone': phone,
        'profile_prompted_at': DateTime.now().toUtc().toIso8601String(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    }
  }

  Future<void> saveProfile(String name, Set<String> newPrefs) async {
    fullName = name;
    prefs = newPrefs;
    notifyListeners();
    if (guest && !AppConfig.demo) {
      await (await _store())?.setStringList(_kGuestPrefs, newPrefs.toList());
    }
    if (AppConfig.hasSupabase && signedIn) {
      await _db.from('profiles').upsert({
        'id': userId,
        'full_name': name,
        'diet_prefs': newPrefs.toList(),
        'updated_at': DateTime.now().toUtc().toIso8601String(),
      });
    }
  }

  /// Saves the user's ingredient lists: in their account when signed in,
  /// on the phone as a guest.
  Future<void> saveFilters(List<IngredientFilter> list) async {
    filters = IngredientFilters.normalise(list);
    notifyListeners();
    if (AppConfig.demo) return;
    if (!signedIn) {
      await (await _store())?.setString(_kGuestFilters, IngredientFilters.encode(filters));
    }
    if (AppConfig.hasSupabase && signedIn) {
      try {
        await _db.from('profiles').upsert({
          'id': userId,
          'ingredient_filters': jsonDecode(IngredientFilters.encode(filters)),
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        });
      } catch (e) {
        debugPrint('Saving ingredient lists failed: $e');
      }
    }
  }

  /// Sets the user's own concern level for one additive (null = back to the app's level).
  Future<void> setAdditiveLevel(String key, Risk? level) async {
    final m = {...additiveLevels};
    if (level == null) {
      m.remove(key);
    } else {
      m[key] = level;
    }
    additiveLevels = m;
    notifyListeners();
    if (AppConfig.demo) return;
    if (!signedIn) {
      await (await _store())?.setString(_kGuestAdditives, jsonEncode(_levelsJson(m)));
    }
    if (AppConfig.hasSupabase && signedIn) {
      try {
        await _db.from('profiles').upsert({
          'id': userId,
          'additive_levels': _levelsJson(m),
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        });
      } catch (e) {
        debugPrint('Saving additive levels failed: $e');
      }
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

  /// A scan served from our own table: only counts the scan (no data sent).
  Future<void> recordProductHit(String barcode) async {
    if (!AppConfig.hasSupabase || barcode.isEmpty) return;
    try {
      await _db.rpc('record_product_hit', params: {'p_barcode': barcode});
    } catch (err) {
      debugPrint('Counting scan failed: $err');
    }
  }

  /// Background save of fresh Open Food Facts data for a saved product that was over
  /// 30 days old: updates the same row (and its last-fetched date), no scan counted.
  Future<void> refreshProduct(Product p, String barcode) async {
    if (!AppConfig.hasSupabase || barcode.isEmpty || p.raw.isEmpty) return;
    try {
      await _db.rpc('refresh_product', params: {
        'p_barcode': p.code.isEmpty ? barcode : p.code,
        'p_data': p.raw,
        'p_score': scoreProduct(p).score,
        'p_ingredients': p.ingredientList,
      });
    } catch (err) {
      debugPrint('Refreshing saved product failed: $err');
    }
  }

  /// A user-submitted product that Open Food Facts still doesn't have: stamps its
  /// last-fetched date so it isn't checked again for 30 days.
  Future<void> markProductChecked(String barcode) async {
    if (!AppConfig.hasSupabase || barcode.isEmpty) return;
    try {
      await _db.rpc('mark_product_checked', params: {'p_barcode': barcode});
    } catch (err) {
      debugPrint('Marking product checked failed: $err');
    }
  }

  bool inHistory(String barcode) => history.any((h) => h.barcode == barcode);

  /// The "+" button in Food Explorer: puts a food in the user's history (guests: on the phone).
  Future<void> addToHistory({
    required String barcode,
    required String name,
    required String brand,
    String? imageUrl,
    required int score,
  }) =>
      addScan(ScanEntry(
        barcode: barcode,
        productName: name,
        brand: brand,
        imageUrl: imageUrl,
        score: score,
        scannedAt: DateTime.now(),
      ));

  // ---- favourites ----
  Future<List<ScanEntry>> _readGuestFavorites() async {
    final raw = (await _store())?.getString(_kGuestFavorites);
    if (raw == null) return [];
    try {
      return (jsonDecode(raw) as List)
          .map((e) => ScanEntry.fromRow(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return [];
    }
  }

  Future<void> _writeGuestFavorites() async {
    await (await _store())
        ?.setString(_kGuestFavorites, jsonEncode(favorites.map((e) => e.toJson()).toList()));
  }

  static Map<String, dynamic> _favRow(String user, ScanEntry e) => {
        'user_id': user,
        'barcode': e.barcode,
        'product_name': e.productName,
        'brand': e.brand,
        'image_url': e.imageUrl,
        'score': e.score,
        'added_at': e.scannedAt.toUtc().toIso8601String(),
      };

  /// Signed in: the account's favourites, plus any added as a guest on this phone
  /// (moved into the account, then cleared from the phone).
  Future<void> _loadFavorites(String user) async {
    try {
      final local = await _readGuestFavorites();
      if (local.isNotEmpty) {
        await _db.from('favorites').upsert([for (final e in local) _favRow(user, e)]);
        await (await _store())?.remove(_kGuestFavorites);
      }
      final rows = await _db
          .from('favorites')
          .select()
          .eq('user_id', user)
          .order('added_at', ascending: false)
          .limit(500);
      favorites = [
        for (final r in rows)
          ScanEntry.fromRow({...r, 'scanned_at': r['added_at']})
      ];
    } catch (e) {
      debugPrint('Loading favourites failed: $e');
    }
    notifyListeners();
  }

  /// Adds the product to favourites, or removes it if it's there. Returns true when
  /// it is now a favourite.
  Future<bool> toggleFavorite(ScanEntry e) async {
    final was = isFavorite(e.barcode);
    if (was) {
      favorites.removeWhere((f) => f.barcode == e.barcode);
    } else {
      favorites.insert(0, e);
    }
    notifyListeners();
    if (AppConfig.demo) return !was;
    if (signedIn && AppConfig.hasSupabase) {
      try {
        if (was) {
          await _db.from('favorites').delete().eq('user_id', userId!).eq('barcode', e.barcode);
        } else {
          await _db.from('favorites').upsert(_favRow(userId!, e));
        }
      } catch (err) {
        debugPrint('Saving favourite failed: $err');
      }
    } else {
      await _writeGuestFavorites();
    }
    return !was;
  }

  Future<void> addScan(ScanEntry e) async {
    history.removeWhere((h) => h.barcode == e.barcode);
    history.insert(0, e);
    if (history.length > _maxHistory) history = history.sublist(0, _maxHistory);
    notifyListeners();
    if (guest && !signedIn && !AppConfig.demo) await _writeGuestHistory();
    if (AppConfig.hasSupabase && signedIn) {
      try {
        // Keep one row per product: drop this product's older scans, then save the new one.
        await _db.from('scans').delete().eq('user_id', userId!).eq('barcode', e.barcode);
        await _db.from('scans').insert(e.toRow(userId!));
      } catch (err) {
        debugPrint('Saving scan failed: $err');
      }
    }
  }

  Future<void> clearHistory() async {
    history = [];
    notifyListeners();
    if (guest && !AppConfig.demo) await (await _store())?.remove(_kGuestHistory);
    if (AppConfig.hasSupabase && signedIn) {
      await _db.from('scans').delete().eq('user_id', userId!);
    }
  }

  // ---- demo mode ----
  void _demoUser(String mail, {String? name}) {
    guest = false;
    userId = 'demo-user';
    email = mail.isEmpty ? 'karan@example.com' : mail;
    fullName = name ?? 'Karan Maru';
    final (f, l) = splitName(fullName);
    firstName = f;
    lastName = l;
    phone = '+1 555 010 0100';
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
