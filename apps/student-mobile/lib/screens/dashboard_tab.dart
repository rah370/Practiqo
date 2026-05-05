import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../api/my_sessions_api.dart';
import '../api/procedures_api.dart';
import '../config.dart';
import '../theme/practiqo_theme.dart';
import '../widgets/practiqo_brand.dart';
import '../widgets/simple_charts.dart';
import 'attempts_screen.dart';
import 'session_screen.dart';
import 'session_report_screen.dart';

/// Student dashboard: profile, KPIs, weekly chart, recent sessions, recommended procedure.
class DashboardTab extends StatefulWidget {
  const DashboardTab({super.key});

  @override
  State<DashboardTab> createState() => _DashboardTabState();
}

class _DashboardTabState extends State<DashboardTab> {
  final _sessionsApi = MySessionsApi();
  final _proceduresApi = ProceduresApi();
  late Future<List<Map<String, dynamic>>> _sessionsFuture;
  late Future<List<Map<String, dynamic>>> _proceduresFuture;

  @override
  void initState() {
    super.initState();
    _sessionsFuture = _sessionsApi.fetchMySessions();
    _proceduresFuture = _proceduresApi.fetchActiveProcedures();
  }

  @override
  void dispose() {
    _sessionsApi.close();
    _proceduresApi.close();
    super.dispose();
  }

  String _displayName() {
    if (!PractiqoConfig.isSupabaseConfigured) return 'Student';
    final meta = Supabase.instance.client.auth.currentUser?.userMetadata;
    final name = meta?['full_name'] as String?;
    if (name != null && name.trim().isNotEmpty) return name.trim();
    final email = Supabase.instance.client.auth.currentUser?.email;
    if (email == null) return 'Student';
    final local = email.split('@').first;
    return local.length > 1 ? '${local[0].toUpperCase()}${local.substring(1)}' : 'Student';
  }

  @override
  Widget build(BuildContext context) {
    return RefreshIndicator(
      onRefresh: () async {
        setState(() {
          _sessionsFuture = _sessionsApi.fetchMySessions();
          _proceduresFuture = _proceduresApi.fetchActiveProcedures();
        });
        await Future.wait([_sessionsFuture, _proceduresFuture]);
      },
      child: CustomScrollView(
        physics: const AlwaysScrollableScrollPhysics(),
        slivers: [
          const SliverToBoxAdapter(child: _BlueHeader()),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 12),
            sliver: SliverToBoxAdapter(
              child: Transform.translate(
                offset: const Offset(0, -28),
                child: _ProfileOverlapCard(displayName: _displayName()),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 0, 20, 8),
            sliver: SliverToBoxAdapter(
              child: Row(
                children: [
                  Text(
                    'Progress overview',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: PractiqoColors.textDark,
                        ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => const AttemptsScreen()),
                      );
                    },
                    child: const Text('View all'),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _sessionsFuture,
              builder: (context, snap) {
                final sessions = snap.data ?? [];
                final completed = sessions.where((s) {
                  final st = (s['status'] as String? ?? '').toLowerCase();
                  return st.contains('complete');
                }).length;
                double? avg;
                final scores = sessions.map((s) => s['overall_score']).whereType<num>().toList();
                if (scores.isNotEmpty) {
                  avg = scores.map((n) => n.toDouble()).reduce((a, b) => a + b) / scores.length;
                }
                final pct = avg != null ? '${avg.round()}%' : '—';
                return Padding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  child: Row(
                    children: [
                      Expanded(child: _miniStatCard(context, Icons.verified_rounded, PractiqoColors.primary, pct, 'Overall score')),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _miniStatCard(
                          context,
                          Icons.check_circle_rounded,
                          PractiqoColors.green,
                          '$completed',
                          'Sessions',
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: _miniStatCard(
                          context,
                          Icons.star_rounded,
                          PractiqoColors.purple,
                          '${sessions.length}',
                          'Attempts',
                        ),
                      ),
                    ],
                  ),
                );
              },
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
            sliver: SliverToBoxAdapter(
              child: Row(
                children: [
                  Text(
                    'Weekly practice trend',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: PractiqoColors.textDark,
                        ),
                  ),
                  const Spacer(),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    decoration: BoxDecoration(
                      color: PractiqoColors.card,
                      borderRadius: BorderRadius.circular(20),
                      border: Border.all(color: PractiqoColors.textDark.withValues(alpha: 0.08)),
                    ),
                    child: Row(
                      children: [
                        Text('This week', style: Theme.of(context).textTheme.labelMedium),
                        const Icon(Icons.expand_more_rounded, size: 18),
                      ],
                    ),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              child: Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(12, 16, 12, 8),
                  child: SizedBox(
                    height: 200,
                    child: _WeeklyMinutesChart(),
                  ),
                ),
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
            sliver: SliverToBoxAdapter(
              child: Row(
                children: [
                  Text(
                    'Recent attempts',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          fontWeight: FontWeight.w800,
                          color: PractiqoColors.textDark,
                        ),
                  ),
                  const Spacer(),
                  TextButton(
                    onPressed: () {
                      Navigator.of(context).push(
                        MaterialPageRoute<void>(builder: (_) => const AttemptsScreen()),
                      );
                    },
                    child: const Text('View all'),
                  ),
                ],
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _sessionsFuture,
              builder: (context, snap) {
                if (snap.connectionState == ConnectionState.waiting) {
                  return const Padding(
                    padding: EdgeInsets.all(32),
                    child: Center(child: CircularProgressIndicator()),
                  );
                }
                if (snap.hasError) {
                  return Padding(
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    child: Text('Could not load attempts.\n${snap.error}', style: const TextStyle(fontSize: 13)),
                  );
                }
                final items = (snap.data ?? []).take(3).toList();
                if (items.isEmpty) {
                  return const Padding(
                    padding: EdgeInsets.symmetric(horizontal: 28, vertical: 8),
                    child: Text('No attempts yet. Start a procedure from Practice.'),
                  );
                }
                return Column(
                  children: items.map((s) {
                    final id = s['id'] as String? ?? '';
                    final status = (s['status'] as String? ?? '').toLowerCase();
                    final name = s['procedure_name'] as String? ?? 'Procedure ${s['procedure_id']}'.trim();
                    final completed = status.contains('complete');
                    return Padding(
                      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 6),
                      child: Material(
                        color: PractiqoColors.card,
                        borderRadius: BorderRadius.circular(14),
                        elevation: 1,
                        shadowColor: Colors.black12,
                        child: InkWell(
                          borderRadius: BorderRadius.circular(14),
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
                            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                            child: Row(
                              children: [
                                Container(
                                  width: 44,
                                  height: 44,
                                  decoration: BoxDecoration(
                                    color: (completed ? PractiqoColors.green : PractiqoColors.orange).withValues(alpha: 0.15),
                                    borderRadius: BorderRadius.circular(12),
                                  ),
                                  child: Icon(
                                    completed ? Icons.healing_rounded : Icons.pending_actions_rounded,
                                    color: completed ? PractiqoColors.green : PractiqoColors.orange,
                                  ),
                                ),
                                const SizedBox(width: 12),
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Text(name, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontWeight: FontWeight.w700)),
                                      Text(
                                        status.isEmpty ? 'Status unknown' : status,
                                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: PractiqoColors.textMuted),
                                      ),
                                    ],
                                  ),
                                ),
                                Container(
                                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: (completed ? PractiqoColors.green : PractiqoColors.red).withValues(alpha: 0.12),
                                    borderRadius: BorderRadius.circular(20),
                                  ),
                                  child: Text(
                                    completed ? 'Completed' : 'Needs review',
                                    style: TextStyle(
                                      fontSize: 11,
                                      fontWeight: FontWeight.w700,
                                      color: completed ? PractiqoColors.green : PractiqoColors.red,
                                    ),
                                  ),
                                ),
                                const Icon(Icons.chevron_right_rounded, color: PractiqoColors.textMuted),
                              ],
                            ),
                          ),
                        ),
                      ),
                    );
                  }).toList(),
                );
              },
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(20, 16, 20, 8),
            sliver: SliverToBoxAdapter(
              child: Text(
                'Recommended next procedure',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                      fontWeight: FontWeight.w800,
                      color: PractiqoColors.textDark,
                    ),
              ),
            ),
          ),
          SliverToBoxAdapter(
            child: FutureBuilder<List<Map<String, dynamic>>>(
              future: _proceduresFuture,
              builder: (context, snap) {
                final list = snap.data ?? [];
                if (list.isEmpty) {
                  return const SizedBox.shrink();
                }
                final p = list.first;
                final id = p['id'] as String? ?? '';
                final title = p['name'] as String? ?? 'Procedure';
                final desc = p['description'] as String? ?? '';
                return Padding(
                  padding: const EdgeInsets.fromLTRB(20, 0, 20, 100),
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 56,
                            height: 56,
                            decoration: BoxDecoration(
                              color: PractiqoColors.purple.withValues(alpha: 0.15),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: const Icon(Icons.medical_information_rounded, color: PractiqoColors.purple, size: 30),
                          ),
                          const SizedBox(width: 14),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                                const SizedBox(height: 4),
                                Text(desc, maxLines: 2, overflow: TextOverflow.ellipsis, style: Theme.of(context).textTheme.bodySmall),
                                const SizedBox(height: 8),
                                Row(
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                                      decoration: BoxDecoration(
                                        color: PractiqoColors.primary.withValues(alpha: 0.1),
                                        borderRadius: BorderRadius.circular(8),
                                      ),
                                      child: const Text('Start here', style: TextStyle(fontSize: 11, fontWeight: FontWeight.w700, color: PractiqoColors.primary)),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                          FilledButton(
                            onPressed: id.isEmpty
                                ? null
                                : () {
                                    Navigator.of(context).push(
                                      MaterialPageRoute<void>(builder: (_) => SessionScreen(procedureId: id)),
                                    );
                                  },
                            child: const Text('Start'),
                          ),
                        ],
                      ),
                    ),
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _BlueHeader extends StatelessWidget {
  const _BlueHeader();

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: EdgeInsets.fromLTRB(12, MediaQuery.paddingOf(context).top + 8, 12, 52),
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          colors: [PractiqoColors.primaryDark, PractiqoColors.primary],
          begin: Alignment.topLeft,
          end: Alignment.bottomRight,
        ),
      ),
      child: Row(
        children: [
          const Expanded(child: Center(child: PractiqoWordmark())),
          const PractiqoNotificationBell(badgeCount: 1),
        ],
      ),
    );
  }
}

class _ProfileOverlapCard extends StatelessWidget {
  const _ProfileOverlapCard({required this.displayName});

  final String displayName;

  @override
  Widget build(BuildContext context) {
    return Card(
      margin: EdgeInsets.zero,
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            Row(
              children: [
                CircleAvatar(
                  radius: 30,
                  backgroundColor: PractiqoColors.primary.withValues(alpha: 0.15),
                  child: Text(
                    displayName.isNotEmpty ? displayName[0].toUpperCase() : '?',
                    style: const TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: PractiqoColors.primary),
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(displayName, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
                      Text(
                        'Nursing student',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: PractiqoColors.textMuted),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Level 2 · Practiqo learner',
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(fontWeight: FontWeight.w600),
                      ),
                    ],
                  ),
                ),
                Icon(Icons.shield_moon_rounded, color: PractiqoColors.primary.withValues(alpha: 0.85), size: 32),
              ],
            ),
            const SizedBox(height: 14),
            ClipRRect(
              borderRadius: BorderRadius.circular(8),
              child: LinearProgressIndicator(
                value: 0.48,
                minHeight: 8,
                backgroundColor: PractiqoColors.primary.withValues(alpha: 0.1),
                color: PractiqoColors.primary,
              ),
            ),
            const SizedBox(height: 6),
            Align(
              alignment: Alignment.centerRight,
              child: Text(
                'Keep practicing to level up',
                style: Theme.of(context).textTheme.labelSmall?.copyWith(color: PractiqoColors.textMuted),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

Widget _miniStatCard(BuildContext context, IconData icon, Color color, String value, String label) {
  return Card(
    margin: EdgeInsets.zero,
    child: Padding(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 8),
      child: Column(
        children: [
          Icon(icon, color: color, size: 26),
          const SizedBox(height: 8),
          Text(value, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 17, color: PractiqoColors.textDark)),
          const SizedBox(height: 2),
          Text(
            label,
            textAlign: TextAlign.center,
            style: Theme.of(context).textTheme.labelSmall?.copyWith(color: PractiqoColors.textMuted, height: 1.1),
          ),
        ],
      ),
    ),
  );
}

/// Placeholder trend (minutes); wire to analytics when available.
class _WeeklyMinutesChart extends StatelessWidget {
  @override
  Widget build(BuildContext context) {
    const days = ['Mon', 'Tue', 'Wed', 'Thu', 'Fri', 'Sat', 'Sun'];
    return const PractiqoCartesianLineChart(
      yValues: [18, 32, 24, 40, 28, 48, 36],
      minY: 0,
      maxY: 60,
      bottomLabels: days,
      yTickInterval: 20,
    );
  }
}
