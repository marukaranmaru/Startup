import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'screens/foods_screen.dart';
import 'screens/history_screen.dart';
import 'screens/home_screen.dart';
import 'screens/login_screen.dart';
import 'screens/profile_screen.dart';
import 'screens/result_screen.dart';
import 'screens/welcome_screen.dart';
import 'services/app_state.dart';
import 'theme.dart';
import 'widgets/food_pattern.dart';

final navigatorKey = GlobalKey<NavigatorState>();

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  if (AppConfig.hasSupabase) {
    await Supabase.initialize(url: AppConfig.supabaseUrl, anonKey: AppConfig.supabaseAnonKey);
  }
  await AppState.I.restore();
  // After Google sign-in the browser sends the user back here: go to Home.
  AppState.I.onExternalSignIn = () => navigatorKey.currentState?.pushAndRemoveUntil(
      MaterialPageRoute(builder: (_) => const HomeScreen()), (_) => false);
  // After Forgot password the emailed link reopens the app: Home, then ask for the new password.
  AppState.I.onPasswordRecovery = () {
    navigatorKey.currentState?.pushAndRemoveUntil(
        MaterialPageRoute(builder: (_) => const HomeScreen()), (_) => false);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final ctx = navigatorKey.currentContext;
      if (ctx != null) showNewPasswordDialog(ctx);
    });
  };
  runApp(const FoodScannerApp());
}

class FoodScannerApp extends StatelessWidget {
  const FoodScannerApp({super.key});

  @override
  Widget build(BuildContext context) {
    // Start screen first (demo builds sign in here), before listening for changes.
    final home = _home;
    // Rebuilds when the user switches Light / Dark / System on the Profile screen.
    return ListenableBuilder(
      listenable: AppState.I,
      builder: (context, _) => MaterialApp(
        title: AppConfig.appName,
        navigatorKey: navigatorKey,
        debugShowCheckedModeBanner: false,
        theme: _light,
        darkTheme: _dark,
        themeMode: AppState.I.themeMode,
        home: home,
        // Page background + faint food pattern behind every page.
        builder: (context, child) => AppBackground(child: child ?? const SizedBox()),
      ),
    );
  }

  // Built once, so rebuilding the app for a theme change doesn't reset the start screen.
  static Widget? _homeCache;
  Widget get _home => _homeCache ??= _startScreen();
  static final _light = AppTheme.light();
  static final _dark = AppTheme.dark();

  /// In DEMO builds, ?shot=<screen> opens a given screen directly (used for screenshots).
  Widget _startScreen() {
    if (AppConfig.demo) {
      final q = Uri.base.queryParameters;
      final shot = q['shot'];
      if (shot != null && shot != 'welcome' && shot != 'login') {
        if (q['guest'] == '1') {
          AppState.I.continueAsGuest();
        } else {
          AppState.I.signIn('karan@example.com', 'demo');
        }
      }
      switch (shot) {
        case 'login':
          return const LoginScreen();
        case 'signup':
          return const LoginScreen(startInSignUp: true);
        case 'home':
          return const HomeScreen();
        case 'history':
          return const HistoryScreen();
        case 'foods':
          return const FoodsScreen();
        case 'profile':
          return const ProfileScreen();
        case 'result':
          return ResultScreen(barcode: q['code'] ?? '0000000000017');
      }
    }
    final s = AppState.I;
    return (s.signedIn || s.guest) ? const HomeScreen() : const WelcomeScreen();
  }
}
