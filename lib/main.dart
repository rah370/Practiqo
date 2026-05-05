import 'dart:io';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart' show WriteBuffer;
import 'package:flutter/material.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';
import 'package:permission_handler/permission_handler.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  runApp(const MaterialApp(home: CameraCheckPage()));
}

class CameraCheckPage extends StatefulWidget {
  const CameraCheckPage({super.key});

  @override
  State<CameraCheckPage> createState() => _CameraCheckPageState();
}

class _CameraCheckPageState extends State<CameraCheckPage> {
  /// `package:camera` only registers Android, iOS, and Web — not desktop.
  bool _cameraPackageUnsupportedOnThisPlatform = false;
  CameraController? _controller;
  /// ML Kit Pose is only implemented for iOS and Android.
  PoseDetector? _poseDetector;
  bool _isBusy = false;
  List<Pose> _poses = [];
  Size? _imageSize;

  @override
  void initState() {
    super.initState();
    if (Platform.isIOS || Platform.isAndroid) {
      _poseDetector = PoseDetector(options: PoseDetectorOptions());
    }
    _initialize();
  }

  Future<void> _initialize() async {
    if (!Platform.isIOS && !Platform.isAndroid) {
      if (mounted) {
        setState(() => _cameraPackageUnsupportedOnThisPlatform = true);
      }
      return;
    }

    final status = await Permission.camera.request();
    if (!status.isGranted) return;

    final cameras = await availableCameras();
    if (cameras.isEmpty) return;

    // Prefer front camera for "check"
    final camera = cameras.firstWhere(
      (c) => c.lensDirection == CameraLensDirection.front,
      orElse: () => cameras.first,
    );

    _controller = CameraController(
      camera,
      ResolutionPreset.medium,
      enableAudio: false,
      imageFormatGroup: Platform.isAndroid
          ? ImageFormatGroup.yuv420
          : ImageFormatGroup.bgra8888,
    );

    await _controller!.initialize();
    if (!mounted) return;

    if (_poseDetector != null) {
      _controller!.startImageStream(_processImage);
    }
    setState(() {});
  }

  @override
  void dispose() {
    _controller?.dispose();
    _poseDetector?.close();
    super.dispose();
  }

  void _processImage(CameraImage image) async {
    final detector = _poseDetector;
    if (detector == null) return;
    if (_isBusy) return;
    _isBusy = true;

    try {
      final inputImage = _inputImageFromCameraImage(image);
      if (inputImage == null) return;

      final poses = await detector.processImage(inputImage);
      
      if (mounted) {
        setState(() {
          _poses = poses;
          _imageSize = Size(image.width.toDouble(), image.height.toDouble());
        });
      }
    } catch (e) {
      debugPrint('Error processing image: $e');
    } finally {
      _isBusy = false;
    }
  }

  InputImage? _inputImageFromCameraImage(CameraImage image) {
    if (_controller == null) return null;

    final camera = _controller!.description;
    final sensorOrientation = camera.sensorOrientation;
    final rotation = InputImageRotationValue.fromRawValue(sensorOrientation);
    if (rotation == null) return null;

    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (format == null) return null;

    if (image.planes.isEmpty) return null;

    final allBytes = WriteBuffer();
    for (final plane in image.planes) {
      allBytes.putUint8List(plane.bytes);
    }
    final bytes = allBytes.done().buffer.asUint8List();

    return InputImage.fromBytes(
      bytes: bytes,
      metadata: InputImageMetadata(
        size: Size(image.width.toDouble(), image.height.toDouble()),
        rotation: rotation,
        format: format,
        bytesPerRow: image.planes.first.bytesPerRow,
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    if (_cameraPackageUnsupportedOnThisPlatform) {
      return Scaffold(
        appBar: AppBar(title: const Text('Camera & Pose Check')),
        body: const Center(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Text(
              'This demo uses package:camera and ML Kit pose detection, which run on '
              'iOS and Android. On macOS, use flutter run with an iOS simulator or '
              'Android emulator, or deploy to a physical phone.',
              textAlign: TextAlign.center,
            ),
          ),
        ),
      );
    }

    if (_controller == null || !_controller!.value.isInitialized) {
      return const Scaffold(body: Center(child: CircularProgressIndicator()));
    }

    return Scaffold(
      appBar: AppBar(title: const Text('Camera & Pose Check')),
      body: Stack(
        fit: StackFit.expand,
        children: [
          CameraPreview(_controller!),
          if (_imageSize != null)
            CustomPaint(
              painter: PosePainter(_poses, _imageSize!, _controller!.description.sensorOrientation),
            ),
          Positioned(
            bottom: 20,
            left: 0,
            right: 0,
            child: Center(
              child: Container(
                padding: const EdgeInsets.all(8),
                color: Colors.black54,
                child: Text(
                  _poseDetector == null
                      ? 'Camera preview — pose detection runs on iOS/Android only'
                      : 'Poses detected: ${_poses.length}',
                  style: const TextStyle(color: Colors.white),
                ),
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class PosePainter extends CustomPainter {
  PosePainter(this.poses, this.imageSize, this.rotation);

  final List<Pose> poses;
  final Size imageSize;
  final int rotation;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 3.0
      ..color = Colors.greenAccent;

    for (final pose in poses) {
      pose.landmarks.forEach((_, landmark) {
        final x = _translateX(landmark.x, size, imageSize);
        final y = _translateY(landmark.y, size, imageSize);
        canvas.drawCircle(Offset(x, y), 4, paint);
      });
    }
  }

  double _translateX(double x, Size size, Size imageSize) {
    // Basic scaling for demonstration
    return x * size.width / imageSize.width;
  }

  double _translateY(double y, Size size, Size imageSize) {
    return y * size.height / imageSize.height;
  }

  @override
  bool shouldRepaint(PosePainter oldDelegate) => true;
}
