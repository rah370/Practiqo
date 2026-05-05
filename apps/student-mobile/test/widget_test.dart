import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:practiqo_student/main.dart';
import 'package:practiqo_student/widgets/auth_shell.dart';

void main() {
  testWidgets('PractiqoApp builds without Supabase defines (dev home)', (WidgetTester tester) async {
    await tester.pumpWidget(const PractiqoApp());
    await tester.pump();

    expect(find.textContaining('Practiqo'), findsWidgets);
  });

  testWidgets('AuthShell shows home when Supabase is not configured', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: AuthShell(),
      ),
    );
    await tester.pump();

    expect(find.text('Select a procedure'), findsOneWidget);
  });
}
