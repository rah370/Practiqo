/// Defaults suit Android emulator: `adb reverse tcp:8000 tcp:8000` then API points at localhost.
class PractiqoConfig {
  static const String apiBase = String.fromEnvironment(
    'PRACTIQO_API',
    defaultValue: 'http://127.0.0.1:8000',
  );

  static const String accessToken = String.fromEnvironment(
    'PRACTIQO_ACCESS_TOKEN',
    defaultValue: '',
  );

  /// Seeded procedure id from API migration `0002_seed_hand_hygiene`.
  static const String handHygieneProcedureId =
      'a0000001-0000-4000-8000-000000000001';

  static Uri get sessionsStartUri => Uri.parse('$apiBase/sessions/start');

  static Uri get mySessionsUri => Uri.parse('$apiBase/users/me/sessions');

  static Uri wsLandmarksUri(String sessionId) {
    final base = apiBase.replaceFirst('http://', 'ws://').replaceFirst('https://', 'wss://');
    final q = accessToken.isEmpty ? '' : '?access_token=${Uri.encodeComponent(accessToken)}';
    return Uri.parse('$base/ws/sessions/$sessionId/landmarks$q');
  }
}
