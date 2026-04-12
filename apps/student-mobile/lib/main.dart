import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import 'config.dart';
import 'widgets/auth_shell.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();

  if (PractiqoConfig.isSupabaseConfigured) {
    await Supabase.initialize(
      url: PractiqoConfig.supabaseUrl,
      anonKey: PractiqoConfig.supabaseAnonKey,
      authOptions: const FlutterAuthClientOptions(
        authFlowType: AuthFlowType.pkce,
      ),
    );
  }

  runApp(const PractiqoApp());
}

class PractiqoApp extends StatelessWidget {
  const PractiqoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Practiqo',
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      home: const AuthShell(),
    );
  }
}
