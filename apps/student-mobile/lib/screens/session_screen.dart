import 'dart:async';
import 'dart:convert';

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import '../api/session_api.dart';
import '../config.dart';
import '../streaming/landmark_socket.dart';
import 'session_report_screen.dart';

/// Live camera + ML Kit pose; streams landmarks over WebSocket; shows rule-engine hints and TTS.
class SessionScreen extends StatefulWidget {
  const SessionScreen({super.key, required this.procedureId});

  final String procedureId;

  @override
  State<SessionScreen> createState() => _SessionScreenState();
}

class _SessionScreenState extends State<SessionScreen> {
  CameraController? _camera;
  PoseDetector? _pose;
  LandmarkSocket? _socket;
  StreamSubscription<dynamic>? _wsSub;
  final _api = SessionApi();
  final FlutterTts _tts = FlutterTts();

  String _status = 'Initializing…';
  String? _sessionId;
  int _acks = 0;
  int? _lastProcessMs;
  bool _processing = false;

  String? _stepName;
  String? _instruction;
  String? _liveLine;
  String? _sessionState;
  double? _overallScore;
  String? _competency;
  int _lastSpeakMs = 0;

  @override
  void initState() {
    super.initState();
    unawaited(_tts.setSpeechRate(0.45));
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
      final session = await _api.startSession(widget.procedureId);
      _sessionId = session['id'] as String?;
      if (_sessionId == null) throw Exception('no session id');
      _socket = LandmarkSocket(_sessionId!);
      _socket!.connect();
      _wsSub = _socket!.stream?.listen(_onWsMessage);
      await _camera!.startImageStream(_onCameraImage);
      setState(() => _status = 'Streaming landmarks');
    } catch (e, st) {
      debugPrint('$e\n$st');
      setState(() => _status = 'Error: $e');
    }
  }

  void _onWsMessage(dynamic e) {
    Map<String, dynamic>? msg;
    if (e is String) {
      try {
        final d = jsonDecode(e);
        if (d is Map<String, dynamic>) msg = d;
      } catch (_) {}
    } else if (e is Map) {
      msg = Map<String, dynamic>.from(e);
    }
    if (msg == null) return;

    if (msg['type'] != 'ack') return;
    final engine = msg['engine'];
    if (engine is! Map) {
      setState(() => _acks++);
      return;
    }
    final eng = Map<String, dynamic>.from(engine);
    final hints = eng['hints'] as List<dynamic>?;
    _maybeSpeakHints(hints);

    setState(() {
      _acks++;
      _stepName = eng['current_step_name'] as String? ?? _stepName;
      _instruction = eng['instruction_text'] as String? ?? _instruction;
      _sessionState = eng['session_status'] as String? ?? _sessionState;
      if (eng['overall_score'] != null) {
        _overallScore = (eng['overall_score'] as num).toDouble();
      }
      _competency = eng['competency_level'] as String? ?? _competency;
      if (hints != null && hints.isNotEmpty) {
        final last = hints.last;
        if (last is Map && last['message'] != null) {
          _liveLine = last['message'] as String;
        }
      }
      final st = eng['session_status'] as String?;
      if (st == 'completed' || eng['done'] == true) {
        _status = 'Procedure complete';
        unawaited(_camera?.stopImageStream());
      }
    });
  }

  void _maybeSpeakHints(List<dynamic>? hints) {
    if (hints == null || hints.isEmpty) return;
    final now = DateTime.now().millisecondsSinceEpoch;
    if (now - _lastSpeakMs < 3500) return;
    for (var i = hints.length - 1; i >= 0; i--) {
      final h = hints[i];
      if (h is! Map) continue;
      final voice = h['voice'] as String?;
      if (voice != null && voice.isNotEmpty) {
        _lastSpeakMs = now;
        unawaited(_tts.speak(voice));
        break;
      }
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

  Future<void> _endSession() async {
    final id = _sessionId;
    if (id == null) return;
    try {
      await _camera?.stopImageStream();
    } catch (_) {}
    setState(() => _status = 'Ending…');
    try {
      await _api.completeSession(id);
    } catch (e) {
      debugPrint('complete: $e');
    }
    if (!mounted) return;
    await Navigator.of(context).pushReplacement(
      MaterialPageRoute<void>(builder: (_) => SessionReportScreen(sessionId: id)),
    );
  }

  @override
  void dispose() {
    unawaited(_tts.stop());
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
      appBar: AppBar(
        title: const Text('Live session'),
        actions: [
          TextButton(
            onPressed: _sessionId == null ? null : _endSession,
            child: const Text('End & report'),
          ),
        ],
      ),
      body: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  '$_status · acks $_acks\nAPI: ${PractiqoConfig.apiBase}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
                if (_stepName != null) Text(_stepName!, style: Theme.of(context).textTheme.titleSmall),
                if (_instruction != null) Text(_instruction!, style: Theme.of(context).textTheme.bodyMedium),
                if (_liveLine != null)
                  Text(_liveLine!, style: TextStyle(color: Theme.of(context).colorScheme.primary)),
                if (_sessionState != null) Text('Session: $_sessionState', style: Theme.of(context).textTheme.labelSmall),
                if (_overallScore != null) Text('Score: $_overallScore ($_competency)'),
              ],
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
