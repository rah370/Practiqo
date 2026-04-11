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
          final mistakes = data['mistake_timeline'] as List<dynamic>? ?? [];
          final suggestions = data['improvement_suggestions'] as List<dynamic>? ?? [];
          final summary = data['summary'] as String?;
          final score = session['overall_score'];
          final competency = data['competency_level'] as String?;
          final procName = session['procedure_name'] as String?;

          return ListView(
            padding: const EdgeInsets.all(16),
            children: [
              if (procName != null) Text(procName, style: Theme.of(context).textTheme.titleLarge),
              if (summary != null) ...[
                const SizedBox(height: 8),
                Text(summary, style: Theme.of(context).textTheme.bodyMedium),
              ],
              const SizedBox(height: 12),
              Text('Status: ${session['status']}', style: Theme.of(context).textTheme.titleMedium),
              if (score != null) Text('Score: $score'),
              if (competency != null) Text('Competency: $competency'),
              if (suggestions.isNotEmpty) ...[
                const SizedBox(height: 16),
                Text('Suggestions', style: Theme.of(context).textTheme.titleSmall),
                ...suggestions.map((s) => Padding(
                      padding: const EdgeInsets.only(top: 4),
                      child: Text('• $s'),
                    )),
              ],
              const SizedBox(height: 16),
              Text('Steps', style: Theme.of(context).textTheme.titleSmall),
              ...steps.map((s) {
                final m = Map<String, dynamic>.from(s as Map);
                final name = m['step_name'] as String? ?? '';
                return ListTile(
                  dense: true,
                  title: Text(name.isEmpty ? '${m['step_id']}' : name),
                  subtitle: Text('${m['status']} · score ${m['score']} · errors ${m['error_count']}'),
                );
              }),
              const SizedBox(height: 16),
              Text('Mistake timeline', style: Theme.of(context).textTheme.titleSmall),
              if (mistakes.isEmpty)
                const Padding(
                  padding: EdgeInsets.only(top: 8),
                  child: Text('No recorded rule violations.'),
                )
              else
                ...mistakes.take(25).map((e) {
                  final m = Map<String, dynamic>.from(e as Map);
                  return ListTile(
                    dense: true,
                    title: Text(m['message'] as String? ?? ''),
                    subtitle: Text('${m['severity']} @ ${m['timestamp_ms']} ms'),
                  );
                }),
              const SizedBox(height: 16),
              Text('Full timeline', style: Theme.of(context).textTheme.titleSmall),
              ...timeline.take(30).map((e) {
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
