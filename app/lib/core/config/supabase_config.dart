/// Supabase environment configuration loaded via `--dart-define`.
///
/// Run with:
/// `flutter run --dart-define=SUPABASE_URL=https://xyz.supabase.co --dart-define=SUPABASE_ANON_KEY=...`
/// Or for local UI/flow testing without Supabase:
/// `flutter run --dart-define=DEMO_MODE=true`
class SupabaseConfig {
  const SupabaseConfig._();

  static const String url = String.fromEnvironment('SUPABASE_URL');
  static const String anonKey = String.fromEnvironment('SUPABASE_ANON_KEY');
  static const bool demoMode = bool.fromEnvironment('DEMO_MODE');

  static bool get isConfigured => url.isNotEmpty && anonKey.isNotEmpty;
}
