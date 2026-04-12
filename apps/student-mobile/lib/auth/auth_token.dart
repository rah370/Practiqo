import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';

/// Bearer token for Practiqo API calls: Supabase session when configured, else compile-time dev token.
String practiqoBearerToken() {
  if (PractiqoConfig.isSupabaseConfigured) {
    return Supabase.instance.client.auth.currentSession?.accessToken ?? '';
  }
  return PractiqoConfig.staticDevAccessToken;
}
