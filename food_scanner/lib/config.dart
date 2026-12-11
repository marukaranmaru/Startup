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

  /// ShopSavvy prices (paid API). Off for now (Dec 2026) so it isn't charged: the
  /// app never calls the shopsavvy-prices function and the card has no ShopSavvy
  /// section. Set to true to bring it back.
  static const shopSavvyEnabled = false;

  static const appName = 'Food Scanner';

  /// Where Help & Support > Submit a Query emails go (the user's email app opens with it filled in).
  static const supportEmail = 'marukaran@gmail.com';

  /// Where people get the app; added to every shared ingredient list so people who
  /// don't have Food Scanner yet can install it. Change this to the Play Store link
  /// once the app is published (the GitHub release only works for people with repo access).
  static const appDownloadUrl = 'https://github.com/marukaranmaru/Startup/releases/tag/food-scanner-latest';
}
