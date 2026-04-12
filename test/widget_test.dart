// Basic smoke test for the root `practiqo` package (`lib/main.dart`).
// Camera and permissions are async; we only assert the first frame builds.

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';

import 'package:practiqo/main.dart';

void main() {
  testWidgets('CameraCheckPage builds initial loading state', (WidgetTester tester) async {
    await tester.pumpWidget(
      const MaterialApp(
        home: CameraCheckPage(),
      ),
    );
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);
  });
}
