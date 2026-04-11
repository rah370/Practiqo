import 'package:flutter/material.dart';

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

class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Practiqo')),
      body: Center(
        child: Column(
          mainAxisAlignment: MainAxisAlignment.center,
          children: [
            const Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'Hand hygiene demo: starts a session, opens the front camera, '
                'runs ML Kit pose, and sends landmarks over WebSocket.\n\n'
                'Run `flutter create .` if android/ios folders are missing. '
                'Use API with DEV_AUTH_BYPASS=true or pass PRACTIQO_ACCESS_TOKEN.',
                textAlign: TextAlign.center,
              ),
            ),
            FilledButton.tonal(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const AttemptsScreen()),
                );
              },
              child: const Text('My attempts'),
            ),
            const SizedBox(height: 12),
            FilledButton(
              onPressed: () {
                Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const SessionScreen()),
                );
              },
              child: const Text('Start camera session'),
            ),
          ],
        ),
      ),
    );
  }
}
