import 'package:flutter/material.dart';

import 'student_shell.dart';

/// Entry after auth (or directly in dev): main student experience with bottom navigation.
class HomeScreen extends StatelessWidget {
  const HomeScreen({super.key});

  @override
  Widget build(BuildContext context) => const StudentShell();
}
