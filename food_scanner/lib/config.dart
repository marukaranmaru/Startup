/// Build-time settings, passed with --dart-define (see README).
class AppConfig {
  // The food-scanner Supabase project. The anon key is meant to ship inside apps:
  // row-level security in supabase/schema.sql decides what it can read and write.
  // A --dart-define (e.g. from GitHub secrets) overrides these when it is not empty.
  static const _defaultSupabaseUrl = 'https://muurlgguetdnscnxvoxx.supabase.co';
  static const _defaultSupabaseAnonKey =
      'eyJhbGciOiJIUzI1NiIsInR5cCI6IkpXVCJ9.eyJpc3MiOiJzdXBhYmFzZSIsInJlZiI6Im11dXJsZ2d1ZXRkbnNjbnh2b3h4Iiwicm9sZSI6ImFub24iLCJpYXQiOjE3OTY2MzkzNDMsImV4cCI6MjExMjIxNTM0M30.SMWzQxlR6TwEGa3mMzWYS6zmbPmLJ0S7R7rGJbiZPyY';
  static const _envSupabaseUrl = String.fromEnvironment('SUPABASE_URL');
  static const _envSupabaseAnonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const supabaseUrl = _envSupabaseUrl == '' ? _defaultSupabaseUrl : _envSupabaseUrl;
  static const supabaseAnonKey =
      _envSupabaseAnonKey == '' ? _defaultSupabaseAnonKey : _envSupabaseAnonKey;

  /// DEMO=true runs with built-in sample products and a fake account, no network.
  /// Used for screenshots and for trying the app before Supabase is set up.
  static const demo = bool.fromEnvironment('DEMO');

  static bool get hasSupabase =>
      !demo && supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  static const appName = 'Food Scanner';

  /// Where Help & Support > Submit a Query emails go (the user's email app opens with it filled in).
  static const supportEmail = 'marukaran@gmail.com';
}
