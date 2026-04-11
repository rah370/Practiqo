import 'package:flutter/material.dart';

import '../api/my_sessions_api.dart';
import 'session_report_screen.dart';

class AttemptsScreen extends StatefulWidget {
  const AttemptsScreen({super.key});

  @override
  State<AttemptsScreen> createState() => _AttemptsScreenState();
}

class _AttemptsScreenState extends State<AttemptsScreen> {
  final _api = MySessionsApi();
  late Future<List<Map<String, dynamic>>> _future;

  @override
  void initState() {
    super.initState();
    _future = _api.fetchMySessions();
  }

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('My attempts')),
      body: FutureBuilder<List<Map<String, dynamic>>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Could not load sessions.\n${snap.error}'),
              ),
            );
          }
          final items = snap.data ?? [];
          if (items.isEmpty) {
            return const Center(child: Text('No sessions yet.'));
          }
          return RefreshIndicator(
            onRefresh: () async {
              setState(() {
                _future = _api.fetchMySessions();
              });
              await _future;
            },
            child: ListView.builder(
              itemCount: items.length,
              itemBuilder: (_, i) {
                final s = items[i];
                final id = s['id'] as String? ?? '';
                final status = s['status'] as String? ?? '';
                final score = s['overall_score'];
                return ListTile(
                  title: Text('$status · ${id.length > 8 ? id.substring(0, 8) : id}…'),
                  subtitle: Text('procedure ${s['procedure_id']}'),
                  trailing: score != null ? Text('$score') : null,
                  onTap: id.isEmpty
                      ? null
                      : () {
                          Navigator.of(context).push(
                            MaterialPageRoute<void>(
                              builder: (_) => SessionReportScreen(sessionId: id),
                            ),
                          );
                        },
                );
              },
            ),
          );
        },
      ),
    );
  }
}
