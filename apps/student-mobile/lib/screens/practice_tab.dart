import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../api/procedures_api.dart';
import '../config.dart';
import '../theme/practiqo_theme.dart';
import '../widgets/practiqo_brand.dart';
import 'attempts_screen.dart';
import 'session_screen.dart';

/// Home / “Practice” hub: procedure grid, search, and primary start action.
class PracticeTab extends StatefulWidget {
  const PracticeTab({super.key});

  @override
  State<PracticeTab> createState() => _PracticeTabState();
}

class _PracticeTabState extends State<PracticeTab> {
  final _api = ProceduresApi();
  final _search = TextEditingController();
  late Future<List<Map<String, dynamic>>> _future;
  String? _selectedId;

  static const _cardColors = [
    PractiqoColors.orange,
    PractiqoColors.primaryLight,
    PractiqoColors.green,
    PractiqoColors.purple,
  ];

  @override
  void initState() {
    super.initState();
    _future = _api.fetchActiveProcedures();
  }

  @override
  void dispose() {
    _api.close();
    _search.dispose();
    super.dispose();
  }

  String _greetingName() {
    if (!PractiqoConfig.isSupabaseConfigured) return 'there';
    final email = Supabase.instance.client.auth.currentUser?.email;
    if (email == null || email.isEmpty) return 'there';
    final local = email.split('@').first;
    if (local.length <= 1) return 'there';
    return local[0].toUpperCase() + local.substring(1);
  }

  void _openSession(String procedureId) {
    Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => SessionScreen(procedureId: procedureId)),
    );
  }

  @override
  Widget build(BuildContext context) {
    return CustomScrollView(
      slivers: [
        SliverToBoxAdapter(
          child: _HeaderGradient(
            greetingName: _greetingName(),
            search: _search,
            onSearchChanged: () => setState(() {}),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 8),
          sliver: SliverToBoxAdapter(
            child: Row(
              children: [
                Text(
                  'Select a procedure',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                        fontWeight: FontWeight.w700,
                        color: PractiqoColors.textDark,
                      ),
                ),
              ],
            ),
          ),
        ),
        FutureBuilder<List<Map<String, dynamic>>>(
          future: _future,
          builder: (context, snap) {
            if (snap.connectionState == ConnectionState.waiting) {
              return const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: CircularProgressIndicator()),
              );
            }
            if (snap.hasError) {
              return SliverFillRemaining(
                hasScrollBody: false,
                child: Padding(
                  padding: const EdgeInsets.all(24),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.cloud_off_outlined, size: 48, color: PractiqoColors.textMuted.withValues(alpha: 0.5)),
                      const SizedBox(height: 12),
                      Text(
                        'Could not load procedures',
                        style: Theme.of(context).textTheme.titleSmall,
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 8),
                      Text(
                        '${snap.error}',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: PractiqoColors.textMuted),
                        textAlign: TextAlign.center,
                      ),
                      const SizedBox(height: 16),
                      FilledButton(
                        onPressed: () => _openSession(PractiqoConfig.handHygieneProcedureId),
                        child: const Text('Try hand hygiene (offline id)'),
                      ),
                      TextButton(
                        onPressed: () => setState(() => _future = _api.fetchActiveProcedures()),
                        child: const Text('Retry'),
                      ),
                    ],
                  ),
                ),
              );
            }
            final raw = snap.data ?? [];
            if (_selectedId == null && raw.isNotEmpty) {
              final firstId = raw.first['id'] as String?;
              if (firstId != null && firstId.isNotEmpty) {
                WidgetsBinding.instance.addPostFrameCallback((_) {
                  if (mounted && _selectedId == null) setState(() => _selectedId = firstId);
                });
              }
            }
            final q = _search.text.trim().toLowerCase();
            final filtered = q.isEmpty
                ? raw
                : raw.where((p) {
                    final name = '${p['name']} ${p['description']}'.toLowerCase();
                    return name.contains(q);
                  }).toList();

            if (filtered.isEmpty) {
              return const SliverFillRemaining(
                hasScrollBody: false,
                child: Center(child: Text('No procedures match your search.')),
              );
            }

            return SliverPadding(
              padding: const EdgeInsets.symmetric(horizontal: 20),
              sliver: SliverGrid(
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 14,
                  crossAxisSpacing: 14,
                  childAspectRatio: 0.92,
                ),
                delegate: SliverChildBuilderDelegate(
                  (context, i) {
                    final p = filtered[i];
                    final id = p['id'] as String? ?? '';
                    final name = p['name'] as String? ?? 'Procedure';
                    final desc = p['description'] as String? ?? '';
                    final color = _cardColors[i % _cardColors.length];
                    final selected = _selectedId == id && id.isNotEmpty;
                    return _ProcedureCard(
                      color: color,
                      title: name,
                      description: desc,
                      selected: selected,
                      onTap: id.isEmpty ? null : () => setState(() => _selectedId = id),
                      onGo: id.isEmpty ? null : () => _openSession(id),
                    );
                  },
                  childCount: filtered.length,
                ),
              ),
            );
          },
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 20, 20, 8),
          sliver: SliverToBoxAdapter(
            child: FilledButton.icon(
              onPressed: (_selectedId == null || _selectedId!.isEmpty)
                  ? null
                  : () => _openSession(_selectedId!),
              icon: const Icon(Icons.videocam_rounded),
              label: const Text('Start practice'),
              style: FilledButton.styleFrom(
                minimumSize: const Size.fromHeight(52),
                backgroundColor: PractiqoColors.primary,
              ),
            ),
          ),
        ),
        SliverPadding(
          padding: const EdgeInsets.fromLTRB(20, 8, 20, 24),
          sliver: SliverToBoxAdapter(child: _ProgressSummaryCard(
            onViewReports: () {
              Navigator.of(context).push(
                MaterialPageRoute<void>(builder: (_) => const AttemptsScreen()),
              );
            },
          )),
        ),
      ],
    );
  }
}

class _HeaderGradient extends StatelessWidget {
  const _HeaderGradient({
    required this.greetingName,
    required this.search,
    required this.onSearchChanged,
  });

  final String greetingName;
  final TextEditingController search;
  final VoidCallback onSearchChanged;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      decoration: const BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.topCenter,
          end: Alignment.bottomCenter,
          colors: [
            PractiqoColors.primaryDark,
            PractiqoColors.primary,
            PractiqoColors.primary,
          ],
        ),
        borderRadius: BorderRadius.vertical(bottom: Radius.circular(28)),
      ),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 22),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                children: [
                  const Expanded(child: Center(child: PractiqoWordmark())),
                  const PractiqoNotificationBell(badgeCount: 2),
                ],
              ),
              const SizedBox(height: 18),
              Align(
                alignment: Alignment.centerLeft,
                child: Text(
                  'Hello, $greetingName 👋',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 22,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              Text(
                'Ready to build your clinical skills?',
                style: TextStyle(color: Colors.white.withValues(alpha: 0.88), fontSize: 14),
              ),
              const SizedBox(height: 16),
              TextField(
                controller: search,
                onChanged: (_) => onSearchChanged(),
                style: const TextStyle(fontSize: 15),
                decoration: const InputDecoration(
                  hintText: 'Search procedures or skills…',
                  prefixIcon: Icon(Icons.search_rounded, color: PractiqoColors.textMuted),
                  filled: true,
                  fillColor: Colors.white,
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.all(Radius.circular(16)),
                    borderSide: BorderSide.none,
                  ),
                  contentPadding: EdgeInsets.symmetric(horizontal: 4, vertical: 12),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProcedureCard extends StatelessWidget {
  const _ProcedureCard({
    required this.color,
    required this.title,
    required this.description,
    required this.selected,
    this.onTap,
    this.onGo,
  });

  final Color color;
  final String title;
  final String description;
  final bool selected;
  final VoidCallback? onTap;
  final VoidCallback? onGo;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: color,
      borderRadius: BorderRadius.circular(18),
      elevation: selected ? 6 : 2,
      shadowColor: Colors.black26,
      child: InkWell(
        borderRadius: BorderRadius.circular(18),
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.all(8),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.25),
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(Icons.medical_services_outlined, color: Colors.white, size: 26),
                  ),
                  const Spacer(),
                  if (selected)
                    const Icon(Icons.check_circle, color: Colors.white, size: 22),
                ],
              ),
              const Spacer(),
              Text(
                title,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  color: Colors.white,
                  fontWeight: FontWeight.w700,
                  fontSize: 15,
                  height: 1.2,
                ),
              ),
              const SizedBox(height: 4),
              Text(
                description,
                maxLines: 2,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.9),
                  fontSize: 12,
                  height: 1.25,
                ),
              ),
              const SizedBox(height: 10),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  style: TextButton.styleFrom(
                    backgroundColor: Colors.white,
                    foregroundColor: color,
                    padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                    minimumSize: Size.zero,
                    tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
                  ),
                  onPressed: onGo,
                  child: const Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text('Go', style: TextStyle(fontWeight: FontWeight.w700)),
                      SizedBox(width: 2),
                      Icon(Icons.arrow_forward_rounded, size: 16),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProgressSummaryCard extends StatelessWidget {
  const _ProgressSummaryCard({required this.onViewReports});

  final VoidCallback onViewReports;

  @override
  Widget build(BuildContext context) {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Text(
                  'Your progress',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
                const Spacer(),
                TextButton(
                  onPressed: onViewReports,
                  child: const Text('View reports ›'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            Row(
              children: [
                Expanded(
                  child: _ringStat(context, label: 'Overall', value: '—', sub: 'Complete a session'),
                ),
                Expanded(
                  child: _iconStat(
                    context,
                    icon: Icons.check_circle_outline,
                    color: PractiqoColors.green,
                    label: 'Completed',
                    value: '—',
                  ),
                ),
                Expanded(
                  child: _iconStat(
                    context,
                    icon: Icons.cancel_outlined,
                    color: PractiqoColors.red,
                    label: 'Needs review',
                    value: '—',
                  ),
                ),
              ],
            ),
            const SizedBox(height: 4),
            Text(
              'Totals appear after you finish sessions.',
              style: Theme.of(context).textTheme.bodySmall?.copyWith(color: PractiqoColors.textMuted),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _ringStat(BuildContext context, {required String label, required String value, required String sub}) {
    return Column(
      children: [
        SizedBox(
          height: 72,
          width: 72,
          child: Stack(
            alignment: Alignment.center,
            children: [
              SizedBox(
                height: 72,
                width: 72,
                child: CircularProgressIndicator(
                  value: null,
                  strokeWidth: 6,
                  backgroundColor: PractiqoColors.primary.withValues(alpha: 0.12),
                  color: PractiqoColors.primary,
                ),
              ),
              Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16, color: PractiqoColors.primary)),
                  Text(label, style: Theme.of(context).textTheme.labelSmall),
                ],
              ),
            ],
          ),
        ),
        const SizedBox(height: 6),
        Text(sub, textAlign: TextAlign.center, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }

  static Widget _iconStat(
    BuildContext context, {
    required IconData icon,
    required Color color,
    required String label,
    required String value,
  }) {
    return Column(
      children: [
        Icon(icon, color: color, size: 28),
        const SizedBox(height: 6),
        Text(value, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
        Text(label, textAlign: TextAlign.center, style: Theme.of(context).textTheme.labelSmall),
      ],
    );
  }
}
