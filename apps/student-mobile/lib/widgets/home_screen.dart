import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../api/procedures_api.dart';
import '../config.dart';
import '../screens/attempts_screen.dart';
import '../screens/session_screen.dart';

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  final _proceduresApi = ProceduresApi();
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _proceduresApi.fetchActiveProcedures();
  }

  @override
  void dispose() {
    _proceduresApi.close();
    super.dispose();
  }

  void _openSession(String procedureId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => SessionScreen(procedureId: procedureId)),
    );
  }

  Future<void> _signOut() async {
    if (PractiqoConfig.isSupabaseConfigured) {
      await Supabase.instance.client.auth.signOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = PractiqoConfig.isSupabaseConfigured
        ? Supabase.instance.client.auth.currentUser?.email
        : null;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Practiqo'),
        actions: [
          if (PractiqoConfig.isSupabaseConfigured)
            TextButton(
              onPressed: _signOut,
              child: const Text('Sign out'),
            ),
        ],
      ),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snap) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (email != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 8),
                  child: Text(email, style: Theme.of(context).textTheme.labelMedium),
                ),
              Text(
                PractiqoConfig.isSupabaseConfigured
                    ? 'Choose a procedure, then use the front camera. API: ${PractiqoConfig.apiBase}'
                    : 'Choose a procedure, then use the front camera. '
                        'API: ${PractiqoConfig.apiBase}. Dev: run API with DEV_AUTH_BYPASS=true or set PRACTIQO_ACCESS_TOKEN.',
                style: Theme.of(context).textTheme.bodySmall,
              ),
              const SizedBox(height: 16),
              FilledButton.tonal(
                onPressed: () {
                  Navigator.of(context).push(
                    MaterialPageRoute<void>(builder: (_) => const AttemptsScreen()),
                  );
                },
                child: const Text('My attempts'),
              ),
              const SizedBox(height: 24),
              Text('Procedures', style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 8),
              if (snap.connectionState == ConnectionState.waiting)
                const Padding(
                  padding: EdgeInsets.all(24),
                  child: Center(child: CircularProgressIndicator()),
                )
              else if (snap.hasError)
                Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text('Could not load procedures.\n${snap.error}'),
                    const SizedBox(height: 8),
                    FilledButton(
                      onPressed: () => _openSession(PractiqoConfig.handHygieneProcedureId),
                      child: const Text('Try seeded hand hygiene (offline id)'),
                    ),
                    TextButton(
                      onPressed: () => setState(() => _future = _proceduresApi.fetchActiveProcedures()),
                      child: const Text('Retry'),
                    ),
                  ],
                )
              else
                ...((snap.data ?? []).map((p) {
                  final id = p['id'] as String? ?? '';
                  final name = p['name'] as String? ?? id;
                  return ListTile(
                    title: Text(name),
                    subtitle: Text(p['description'] as String? ?? ''),
                    trailing: const Icon(Icons.videocam_outlined),
                    onTap: id.isEmpty ? null : () => _openSession(id),
                  );
                })),
            ],
          );
        },
      ),
    );
  }
}
