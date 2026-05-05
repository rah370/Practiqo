import 'package:flutter/material.dart';

import '../api/my_sessions_api.dart';
import '../theme/practiqo_theme.dart';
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
      backgroundColor: PractiqoColors.surface,
      appBar: AppBar(
        title: const Text('My attempts'),
      ),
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
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: [
                    const Icon(Icons.cloud_off_outlined, size: 48, color: PractiqoColors.textMuted),
                    const SizedBox(height: 12),
                    Text('Could not load sessions.\n${snap.error}', textAlign: TextAlign.center),
                    const SizedBox(height: 16),
                    FilledButton(
                      onPressed: () => setState(() => _future = _api.fetchMySessions()),
                      child: const Text('Retry'),
                    ),
                  ],
                ),
              ),
            );
          }
          final items = snap.data ?? [];
          if (items.isEmpty) {
            return const Center(child: Text('No sessions yet. Start a procedure from Practice.'));
          }
          return RefreshIndicator(
            color: PractiqoColors.primary,
            onRefresh: () async {
              setState(() => _future = _api.fetchMySessions());
              await _future;
            },
            child: ListView.separated(
              padding: const EdgeInsets.fromLTRB(20, 12, 20, 32),
              itemCount: items.length,
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, i) {
                final s = items[i];
                final id = s['id'] as String? ?? '';
                final status = (s['status'] as String? ?? '').toLowerCase();
                final completed = status.contains('complete');
                final name = s['procedure_name'] as String? ?? 'Procedure ${s['procedure_id']}';
                final score = s['overall_score'];
                return Material(
                  color: PractiqoColors.card,
                  borderRadius: BorderRadius.circular(16),
                  elevation: 1,
                  shadowColor: Colors.black12,
                  child: InkWell(
                    borderRadius: BorderRadius.circular(16),
                    onTap: id.isEmpty
                        ? null
                        : () {
                            Navigator.of(context).push(
                              MaterialPageRoute<void>(
                                builder: (_) => SessionReportScreen(sessionId: id),
                              ),
                            );
                          },
                    child: Padding(
                      padding: const EdgeInsets.all(14),
                      child: Row(
                        children: [
                          Container(
                            width: 48,
                            height: 48,
                            decoration: BoxDecoration(
                              color: (completed ? PractiqoColors.green : PractiqoColors.orange).withValues(alpha: 0.14),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Icon(
                              completed ? Icons.assignment_turned_in_rounded : Icons.pending_actions_rounded,
                              color: completed ? PractiqoColors.green : PractiqoColors.orange,
                            ),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  name,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  status.isEmpty ? 'Unknown status' : status,
                                  style: Theme.of(context).textTheme.bodySmall?.copyWith(color: PractiqoColors.textMuted),
                                ),
                              ],
                            ),
                          ),
                          if (score != null)
                            Text(
                              '${score is num ? score.round() : score}%',
                              style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 16, color: PractiqoColors.primary),
                            ),
                          const SizedBox(width: 4),
                          const Icon(Icons.chevron_right_rounded, color: PractiqoColors.textMuted),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          );
        },
      ),
    );
  }
}
