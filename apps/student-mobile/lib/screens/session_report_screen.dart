import 'package:flutter/material.dart';

import '../api/session_api.dart';

/// Loads [GET /sessions/{id}/report] after a session ends.
class SessionReportScreen extends StatefulWidget {
  const SessionReportScreen({super.key, required this.sessionId});

  final String sessionId;

  @override
  State<SessionReportScreen> createState() => _SessionReportScreenState();
}

class _SessionReportScreenState extends State<SessionReportScreen> {
  final _api = SessionApi();
  late Future<Map<String, dynamic>> _future;

  @override
  void initState() {
    super.initState();
    _future = _api.getReport(widget.sessionId);
  }

  @override
  void dispose() {
    _api.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Session report')),
      body: FutureBuilder<Map<String, dynamic>>(
        future: _future,
        builder: (context, snap) {
          if (snap.connectionState == ConnectionState.waiting) {
            return const Center(child: CircularProgressIndicator());
          }
          if (snap.hasError) {
            return Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Could not load report.\n${snap.error}'),
              ),
            );
          }
          final data = snap.data!;
          final session = data['session'] as Map<String, dynamic>? ?? {};
          final steps = data['steps'] as List<dynamic>? ?? [];
          final timeline = data['feedback_timeline'] as List<dynamic>? ?? [];
          final score = session['overall_score'];
          final competency = data['competency_level'] as String?;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              Text('Status: ${session['status']}', style: Theme.of(context).textTheme.titleMedium),
              if (score != null) Text('Score: $score'),
              if (competency != null) Text('Competency: $competency'),
              const SizedBox(height: 16),
              Text('Steps', style: Theme.of(context).textTheme.titleSmall),
              ...steps.map((s) {
                final m = Map<String, dynamic>.from(s as Map);
                return ListTile(
                  dense: true,
                  title: Text('${m['status']} · ${m['step_id']}'),
                  subtitle: Text('score ${m['score']} · errors ${m['error_count']}'),
                );
              }),
              const SizedBox(height: 16),
              Text('Feedback timeline', style: Theme.of(context).textTheme.titleSmall),
              ...timeline.take(20).map((e) {
                final m = Map<String, dynamic>.from(e as Map);
                return ListTile(
                  dense: true,
                  title: Text('${m['event_type']}: ${m['message']}'),
                  subtitle: Text('${m['severity']} @ ${m['timestamp_ms']} ms'),
                );
              }),
            ],
          );
        },
      ),
    );
  }
}
