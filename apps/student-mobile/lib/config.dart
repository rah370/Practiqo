/// API base: `flutter run --dart-define=PRACTIQO_API=http://10.0.2.2:8000` (Android emulator).
///
/// **Supabase auth** (recommended): pass both at build/run time:
/// `--dart-define=SUPABASE_URL=https://xxx.supabase.co --dart-define=SUPABASE_ANON_KEY=eyJ...`
/// When set, the app shows a login screen and sends the Supabase access token to the Practiqo API.
/// The API must have `SUPABASE_JWT_SECRET` matching your Supabase project (Settings → API → JWT Secret).
///
/// **Dev bypass**: leave Supabase defines empty and run the API with `DEV_AUTH_BYPASS=true`.
/// Optional: `--dart-define=PRACTIQO_ACCESS_TOKEN=...` if you use a static JWT instead.
class PractiqoConfig {
  static const String apiBase = String.fromEnvironment(
    'PRACTIQO_API',
    defaultValue: 'http://127.0.0.1:8000',
  );

  /// Only used when [isSupabaseConfigured] is false (dev / CI).
  static const String staticDevAccessToken = String.fromEnvironment(
    'PRACTIQO_ACCESS_TOKEN',
    defaultValue: '',
  );

  static const String supabaseUrl = String.fromEnvironment(
    'SUPABASE_URL',
    defaultValue: '',
  );

  static const String supabaseAnonKey = String.fromEnvironment(
    'SUPABASE_ANON_KEY',
    defaultValue: '',
  );

  static bool get isSupabaseConfigured =>
      supabaseUrl.isNotEmpty && supabaseAnonKey.isNotEmpty;

  /// Seeded procedure id from API migration `0002_seed_hand_hygiene`.
  static const String handHygieneProcedureId =
      'a0000001-0000-4000-8000-000000000001';

  static Uri get sessionsStartUri => Uri.parse('$apiBase/sessions/start');

  static Uri get mySessionsUri => Uri.parse('$apiBase/users/me/sessions');

  static Uri wsLandmarksUri(String sessionId, String bearerToken) {
    final base = apiBase.replaceFirst('http://', 'ws://').replaceFirst('https://', 'wss://');
    final q = bearerToken.isEmpty
        ? ''
        : '?access_token=${Uri.encodeComponent(bearerToken)}';
    return Uri.parse('$base/ws/sessions/$sessionId/landmarks$q');
  }
}
