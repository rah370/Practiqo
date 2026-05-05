import 'dart:math' as math;

import 'package:flutter/material.dart';

/// Simulator-safe UI preview of the Practiqo camera + pose overlay layout.
/// The main app links Google ML Kit, which does not support arm64 iOS simulators.
void main() {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(
    MaterialApp(
      theme: ThemeData(useMaterial3: true, colorSchemeSeed: Colors.teal),
      home: const CameraPosePreviewPage(),
    ),
  );
}

class CameraPosePreviewPage extends StatefulWidget {
  const CameraPosePreviewPage({super.key});

  @override
  State<CameraPosePreviewPage> createState() => _CameraPosePreviewPageState();
}

class _CameraPosePreviewPageState extends State<CameraPosePreviewPage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _pulse;

  /// Fake “source” resolution like a camera frame.
  static const Size _fakeFrame = Size(720, 1280);

  /// Sample landmark positions in frame coordinates (like ML Kit).
  static final List<Offset> _demoLandmarks = [
    const Offset(360, 180),
    const Offset(320, 280),
    const Offset(400, 280),
    const Offset(300, 400),
    const Offset(420, 400),
    const Offset(340, 520),
    const Offset(380, 520),
    const Offset(360, 620),
  ];

  @override
  void initState() {
    super.initState();
    _pulse = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 2),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _pulse.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('Camera & Pose Check (preview)')),
      body: Stack(
        fit: StackFit.expand,
        children: [
          ColoredBox(
            color: const Color(0xFF1A1A2E),
            child: Center(
              child: AnimatedBuilder(
                animation: _pulse,
                builder: (context, _) {
                  final t = _pulse.value;
                  return Icon(
                    Icons.videocam_outlined,
                    size: 120 + 20 * math.sin(t * math.pi),
                    color: Colors.white24,
                  );
                },
              ),
            ),
          ),
          LayoutBuilder(
            builder: (context, constraints) {
              return CustomPaint(
                size: Size(constraints.maxWidth, constraints.maxHeight),
                painter: DemoPosePainter(
                  landmarks: _demoLandmarks,
                  frameSize: _fakeFrame,
                  sensorOrientation: 90,
                ),
              );
            },
          ),
          Positioned(
            bottom: 20,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                decoration: BoxDecoration(
                  color: Colors.black54,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: const Text(
                  'Simulator preview — poses detected: 1 (mock)',
                  style: TextStyle(color: Colors.white),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// Mirrors PosePainter scaling from the real app [main.dart].
class DemoPosePainter extends CustomPainter {
  DemoPosePainter({
    required this.landmarks,
    required this.frameSize,
    required this.sensorOrientation,
  });

  final List<Offset> landmarks;
  final Size frameSize;
  final int sensorOrientation;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3
      ..color = Colors.greenAccent;

    for (final p in landmarks) {
      final x = p.dx * size.width / frameSize.width;
      final y = p.dy * size.height / frameSize.height;
      canvas.drawCircle(Offset(x, y), 4, paint);
    }
  }

  @override
  bool shouldRepaint(covariant DemoPosePainter oldDelegate) =>
      oldDelegate.landmarks != landmarks ||
      oldDelegate.frameSize != frameSize ||
      oldDelegate.sensorOrientation != sensorOrientation;
}
