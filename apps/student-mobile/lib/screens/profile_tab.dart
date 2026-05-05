import 'package:flutter/material.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config.dart';
import '../theme/practiqo_theme.dart';

class ProfileTab extends StatelessWidget {
  const ProfileTab({super.key});

  Future<void> _signOut(BuildContext context) async {
    if (PractiqoConfig.isSupabaseConfigured) {
      await Supabase.instance.client.auth.signOut();
    }
  }

  @override
  Widget build(BuildContext context) {
    final email = PractiqoConfig.isSupabaseConfigured
        ? Supabase.instance.client.auth.currentUser?.email
        : null;

    return ListView(
      padding: const EdgeInsets.fromLTRB(20, 24, 20, 120),
      children: [
        Text('Profile', style: Theme.of(context).textTheme.headlineSmall?.copyWith(fontWeight: FontWeight.w800)),
        const SizedBox(height: 20),
        Card(
          child: Padding(
            padding: const EdgeInsets.all(20),
            child: Row(
              children: [
                CircleAvatar(
                  radius: 36,
                  backgroundColor: PractiqoColors.primary.withValues(alpha: 0.15),
                  child: Text(
                    (email != null && email.isNotEmpty) ? email[0].toUpperCase() : 'P',
                    style: const TextStyle(fontSize: 28, fontWeight: FontWeight.w800, color: PractiqoColors.primary),
                  ),
                ),
                const SizedBox(width: 16),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        email ?? 'Dev mode (no Supabase)',
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        PractiqoConfig.isSupabaseConfigured
                            ? 'Signed in with Supabase'
                            : 'Using PRACTIQO_API / dev token for API calls',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(color: PractiqoColors.textMuted),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
        ),
        const SizedBox(height: 16),
        if (PractiqoConfig.isSupabaseConfigured)
          FilledButton.tonal(
            onPressed: () => _signOut(context),
            child: const Text('Sign out'),
          ),
        const SizedBox(height: 28),
        Text('About', style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w700)),
        const SizedBox(height: 8),
        Text(
          'Practiqo is for skills practice only. It does not replace an instructor or clinical judgment.',
          style: Theme.of(context).textTheme.bodySmall?.copyWith(color: PractiqoColors.textMuted, height: 1.45),
        ),
        const SizedBox(height: 12),
        SelectableText(
          'API: ${PractiqoConfig.apiBase}',
          style: Theme.of(context).textTheme.labelSmall?.copyWith(color: PractiqoColors.textMuted),
        ),
      ],
    );
  }
}
