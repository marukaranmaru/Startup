/// Build-time settings, passed with --dart-define (see README).
class AppConfig {
  static const supabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const supabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');

  /// DEMO=true runs with built-in sample products and a fake account, no network.
  /// Used for screenshots and for trying the app before Supabase is set up.
  static const demo = bool.fromEnvironment('DEMO');

  static bool get hasSupabase =>
      !demo && supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  static const appName = 'Food Scanner';
}
