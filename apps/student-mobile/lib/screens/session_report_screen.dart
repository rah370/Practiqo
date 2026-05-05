import 'package:flutter/material.dart';

import '../api/session_api.dart';
import '../theme/practiqo_theme.dart';
import '../widgets/practiqo_brand.dart';
import '../widgets/simple_charts.dart';
import 'session_screen.dart';

/// Loads [GET /sessions/{id}/report] after a session ends — performance report layout.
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
    return FutureBuilder<Map<String, dynamic>>(
      future: _future,
      builder: (context, snap) {
        if (snap.connectionState == ConnectionState.waiting) {
          return const Scaffold(
            body: Center(child: CircularProgressIndicator()),
          );
        }
        if (snap.hasError) {
          return Scaffold(
            appBar: AppBar(title: const Text('Report')),
            body: Center(
              child: Padding(
                padding: const EdgeInsets.all(24),
                child: Text('Could not load report.\n${snap.error}', textAlign: TextAlign.center),
              ),
            ),
          );
        }
        final data = snap.data!;
        final session = data['session'] as Map<String, dynamic>? ?? {};
        final steps = data['steps'] as List<dynamic>? ?? [];
        final mistakes = data['mistake_timeline'] as List<dynamic>? ?? [];
        final suggestions = data['improvement_suggestions'] as List<dynamic>? ?? [];
        final summary = data['summary'] as String?;
        final scoreNum = session['overall_score'];
        final double? score =
            scoreNum is num ? scoreNum.toDouble().clamp(0.0, 100.0).toDouble() : null;
        final competency = data['competency_level'] as String? ?? session['competency_level'] as String?;
        final procName = session['procedure_name'] as String? ?? 'Practice session';
        final procedureId = session['procedure_id'] as String?;

        final stepsDone = steps.where((s) {
          final m = Map<String, dynamic>.from(s as Map);
          final st = (m['status'] as String? ?? '').toLowerCase();
          return st.contains('complete') || st.contains('pass');
        }).length;
        final missed = steps.length - stepsDone;

        return Scaffold(
          backgroundColor: PractiqoColors.surface,
          body: CustomScrollView(
            slivers: [
              SliverAppBar(
                expandedHeight: 168,
                pinned: true,
                backgroundColor: PractiqoColors.primary,
                foregroundColor: Colors.white,
                leading: IconButton(
                  icon: const Icon(Icons.arrow_back_rounded),
                  onPressed: () => Navigator.of(context).pop(),
                ),
                flexibleSpace: FlexibleSpaceBar(
                  background: Container(
                    decoration: const BoxDecoration(
                      gradient: LinearGradient(
                        colors: [PractiqoColors.primaryDark, PractiqoColors.primary],
                        begin: Alignment.topLeft,
                        end: Alignment.bottomRight,
                      ),
                    ),
                    child: SafeArea(
                      child: Padding(
                        padding: const EdgeInsets.fromLTRB(16, 48, 16, 16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            const Center(child: PractiqoWordmark(compact: true)),
                            const SizedBox(height: 12),
                            const Text(
                              'Performance report',
                              style: TextStyle(color: Colors.white, fontSize: 24, fontWeight: FontWeight.w800),
                            ),
                            Text(
                              procName,
                              style: TextStyle(color: Colors.white.withValues(alpha: 0.9), fontSize: 15),
                            ),
                          ],
                        ),
                      ),
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                sliver: SliverToBoxAdapter(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Row(
                        children: [
                          SizedBox(
                            width: 100,
                            height: 100,
                            child: score != null
                                ? PractiqoScoreRing(percent: score, size: 100, stroke: 14)
                                : const Center(child: Text('—', style: TextStyle(fontSize: 28, fontWeight: FontWeight.w800))),
                          ),
                          const SizedBox(width: 16),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  'Overall score',
                                  style: Theme.of(context).textTheme.labelMedium?.copyWith(color: PractiqoColors.textMuted),
                                ),
                                Text(
                                  score != null ? '${score.round()}%' : '—',
                                  style: const TextStyle(
                                    fontSize: 32,
                                    fontWeight: FontWeight.w900,
                                    color: PractiqoColors.primary,
                                  ),
                                ),
                                Text(
                                  competency ?? 'Summary',
                                  style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                                ),
                                if (summary != null) ...[
                                  const SizedBox(height: 6),
                                  Text(
                                    summary,
                                    style: TextStyle(
                                      color: PractiqoColors.green.withValues(alpha: 0.95),
                                      fontSize: 13,
                                      height: 1.35,
                                    ),
                                  ),
                                ],
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                sliver: SliverToBoxAdapter(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      child: Row(
                        children: [
                          Expanded(
                            child: _metricCol(
                              context,
                              icon: Icons.check_circle_rounded,
                              color: PractiqoColors.green,
                              value: '$stepsDone',
                              label: 'Steps completed',
                            ),
                          ),
                          Container(width: 1, height: 52, color: PractiqoColors.textMuted.withValues(alpha: 0.15)),
                          Expanded(
                            child: _metricCol(
                              context,
                              icon: Icons.cancel_rounded,
                              color: PractiqoColors.red,
                              value: '${missed < 0 ? 0 : missed}',
                              label: 'Missed steps',
                            ),
                          ),
                          Container(width: 1, height: 52, color: PractiqoColors.textMuted.withValues(alpha: 0.15)),
                          Expanded(
                            child: _metricCol(
                              context,
                              icon: Icons.shield_rounded,
                              color: PractiqoColors.primary,
                              value: score != null ? '${(score * 0.92).round()}%' : '—',
                              label: 'Safety index',
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              if (mistakes.isNotEmpty)
                SliverPadding(
                  padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                  sliver: SliverToBoxAdapter(
                    child: Text(
                      'Common issues',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                ),
              if (mistakes.isNotEmpty)
                SliverPadding(
                  padding: const EdgeInsets.symmetric(horizontal: 20),
                  sliver: SliverToBoxAdapter(
                    child: Card(
                      child: Padding(
                        padding: const EdgeInsets.all(16),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: mistakes.take(6).map((e) {
                            final m = Map<String, dynamic>.from(e as Map);
                            final msg = m['message'] as String? ?? '';
                            return Padding(
                              padding: const EdgeInsets.only(bottom: 10),
                              child: Row(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Container(
                                    width: 8,
                                    height: 8,
                                    margin: const EdgeInsets.only(top: 5),
                                    decoration: const BoxDecoration(color: PractiqoColors.red, shape: BoxShape.circle),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(child: Text(msg, style: const TextStyle(height: 1.35))),
                                ],
                              ),
                            );
                          }).toList(),
                        ),
                      ),
                    ),
                  ),
                ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                sliver: SliverToBoxAdapter(
                  child: Text(
                    'Improvement tips',
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.symmetric(horizontal: 20),
                sliver: SliverToBoxAdapter(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: suggestions.isEmpty
                          ? const Text('Great work — no specific tips from this run.')
                          : Column(
                              children: suggestions.map((s) {
                                final t = '$s';
                                return Padding(
                                  padding: const EdgeInsets.only(bottom: 12),
                                  child: Row(
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      Container(
                                        width: 28,
                                        height: 28,
                                        decoration: BoxDecoration(
                                          color: PractiqoColors.primary.withValues(alpha: 0.12),
                                          shape: BoxShape.circle,
                                        ),
                                        child: const Icon(Icons.tips_and_updates_outlined, size: 16, color: PractiqoColors.primary),
                                      ),
                                      const SizedBox(width: 10),
                                      Expanded(child: Text(t, style: const TextStyle(height: 1.4))),
                                    ],
                                  ),
                                );
                              }).toList(),
                            ),
                    ),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 12, 20, 8),
                sliver: SliverToBoxAdapter(
                  child: FilledButton.icon(
                    onPressed: procedureId == null || procedureId.isEmpty
                        ? null
                        : () {
                            Navigator.of(context).pushReplacement(
                              MaterialPageRoute<void>(
                                builder: (_) => SessionScreen(procedureId: procedureId),
                              ),
                            );
                          },
                    icon: const Icon(Icons.videocam_rounded),
                    label: const Text('Practice again'),
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
                sliver: SliverToBoxAdapter(
                  child: Row(
                    children: [
                      Text(
                        'Progress snapshot',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                      ),
                      const Spacer(),
                      Text(
                        'Per-step scores',
                        style: Theme.of(context).textTheme.labelMedium?.copyWith(color: PractiqoColors.green),
                      ),
                    ],
                  ),
                ),
              ),
              SliverPadding(
                padding: const EdgeInsets.fromLTRB(20, 0, 20, 32),
                sliver: SliverToBoxAdapter(
                  child: Card(
                    child: Padding(
                      padding: const EdgeInsets.fromLTRB(8, 16, 8, 8),
                      child: SizedBox(
                        height: 200,
                        child: _StepScoreLine(steps: steps, overall: score),
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }

  static Widget _metricCol(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String value,
    required String label,
  }) {
    return Column(
      children: [
        Icon(icon, color: color, size: 26),
        const SizedBox(height: 6),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w900, fontSize: 18)),
        Text(
          label,
          textAlign: TextAlign.center,
          style: Theme.of(context).textTheme.labelSmall?.copyWith(color: PractiqoColors.textMuted),
        ),
      ],
    );
  }
}

class _StepScoreLine extends StatelessWidget {
  const _StepScoreLine({required this.steps, required this.overall});

  final List<dynamic> steps;
  final double? overall;

  @override
  Widget build(BuildContext context) {
    final List<double> scores = steps.map((s) {
      final m = Map<String, dynamic>.from(s as Map);
      final sc = m['score'];
      return sc is num ? sc.toDouble().clamp(0.0, 100.0).toDouble() : 0.0;
    }).toList();
    if (scores.isEmpty && overall == null) {
      return const Center(child: Text('No step scores in this report.'));
    }
    final List<double> series =
        scores.isEmpty ? <double>[overall ?? 0.0] : scores;
    final bottom = List.generate(series.length, (i) => 'S${i + 1}');
    return PractiqoCartesianLineChart(
      yValues: series,
      minY: 0,
      maxY: 100,
      bottomLabels: bottom,
      yTickInterval: 25,
      yAxisSuffix: '%',
    );
  }
}
