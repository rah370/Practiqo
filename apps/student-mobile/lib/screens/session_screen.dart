import 'dart:async';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:google_mlkit_commons/google_mlkit_commons.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import '../api/session_api.dart';
import '../config.dart';
import '../streaming/landmark_socket.dart';

/// Live camera + ML Kit pose; streams normalized landmark JSON over WebSocket.
class SessionScreen extends StatefulWidget {
  const SessionScreen({super.key});

  @override
  State<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends State<SessionScreen> {
  CameraController? _camera;
  PoseDetector? _pose;
  LandmarkSocket? _socket;
  StreamSubscription<dynamic>? _wsSub;
  final _api = SessionApi();
  String _status = 'Initializing…';
  String? _sessionId;
  int _acks = 0;
  int? _lastProcessMs;
  bool _processing = false;

  @override
  void initState() {
    super.initState();
    _boot();
  }

  Future<void> _boot() async {
    try {
      final cams = await availableCameras();
      if (cams.isEmpty) {
        setState(() => _status = 'No camera found');
        return;
      }
      final cam = cams.firstWhere(
        (c) => c.lensDirection == CameraLensDirection.front,
        orElse: () => cams.first,
      );
      _camera = CameraController(cam, ResolutionPreset.medium, enableAudio: false);
      await _camera!.initialize();
      _pose = PoseDetector(options: PoseDetectorOptions());
      final session = await _api.startSession(PractiqoConfig.handHygieneProcedureId);
      _sessionId = session['id'] as String?;
      if (_sessionId == null) throw Exception('no session id');
      _socket = LandmarkSocket(_sessionId!);
      _socket!.connect();
      _wsSub = _socket!.stream?.listen((dynamic e) {
        if (e is String && e.contains('ack')) {
          setState(() => _acks++);
        }
      });
      await _camera!.startImageStream(_onCameraImage);
      setState(() => _status = 'Streaming landmarks');
    } catch (e, st) {
      debugPrint('$e\n$st');
      setState(() => _status = 'Error: $e');
    }
  }

  Future<void> _onCameraImage(CameraImage image) async {
    final pose = _pose;
    final cam = _camera;
    final sock = _socket;
    if (pose == null || cam == null || sock == null || !cam.value.isInitialized) return;
    if (_processing) return;

    final now = DateTime.now().millisecondsSinceEpoch;
    if (_lastProcessMs != null && now - _lastProcessMs! < 250) return;
    _lastProcessMs = now;
    _processing = true;

    try {
      final input = _inputImageFromCamera(image, cam);
      if (input == null) return;
      final poses = await pose.processImage(input);
      if (poses.isEmpty) return;
      final p = poses.first;
      final landmarks = <Map<String, dynamic>>[];
      p.landmarks.forEach((type, lm) {
        landmarks.add({
          'type': type.name,
          'x': lm.x,
          'y': lm.y,
          'z': lm.z,
          'likelihood': lm.likelihood,
        });
      });
      sock.sendLandmarks(
        timestampMs: DateTime.now().millisecondsSinceEpoch,
        poseLandmarks: landmarks,
        handsLandmarks: const [],
      );
    } catch (e) {
      debugPrint('pose frame error: $e');
    } finally {
      _processing = false;
    }
  }

  InputImage? _inputImageFromCamera(CameraImage image, CameraController cam) {
    final rotation = InputImageRotationValue.fromRawValue(cam.description.sensorOrientation);
    if (rotation == null) return null;
    final format = InputImageFormatValue.fromRawValue(image.format.raw);
    if (format == null) return null;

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
  void dispose() {
    unawaited(_wsSub?.cancel());
    unawaited(_camera?.stopImageStream());
    _camera?.dispose();
    _pose?.close();
    unawaited(_socket?.close());
    _api.close();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final cam = _camera;
    return Scaffold(
      appBar: AppBar(title: const Text('Live session')),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Text(
              '$_status · session ${_sessionId ?? "…"} · acks $_acks\n'
              'API: ${PractiqoConfig.apiBase}',
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
          Expanded(
            child: cam != null && cam.value.isInitialized
                ? CameraPreview(cam)
                : const Center(child: CircularProgressIndicator()),
          ),
        ],
      ),
    );
  }
}
