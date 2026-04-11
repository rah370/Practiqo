import 'package:flutter/material.dart';

import 'api/procedures_api.dart';
import 'config.dart';
import 'screens/attempts_screen.dart';
import 'screens/session_screen.dart';

void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const PractiqoApp());
}

class PractiqoApp extends StatelessWidget {
  const PractiqoApp({super.key});

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'Practiqo',
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      home: const HomeScreen(),
    );
  }
}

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

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Practiqo')),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snap) {
          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text(
                'Choose a procedure, then use the front camera. '
                'API: ${PractiqoConfig.apiBase}. Use DEV_AUTH_BYPASS or PRACTIQO_ACCESS_TOKEN.',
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
