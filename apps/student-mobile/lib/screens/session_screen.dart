import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import '../api/session_api.dart';
import '../config.dart';
import '../streaming/landmark_socket.dart';
import '../widgets/pose_overlay_painter.dart';
import 'session_report_screen.dart';

/// Live camera + ML Kit pose; WebSocket rule engine; TTS with severity-aware cooldown; skeleton overlay.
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

  String _status = 'Consent required…';
  String? _sessionId;
  int _acks = 0;
  int? _lastProcessMs;
  bool _processing = false;
  bool _noCameraAvailable = false;

  String? _stepName;
  String? _instruction;
  String? _liveLine;
  String _liveSeverity = 'info';
  String? _sessionState;
  double? _overallScore;
  String? _competency;
  int _lastSpeakMs = 0;
  Map<String, Offset> _normLandmarks = {};
  String _anglesText = '';

  @override
  void initState() {
    super.initState();
    unawaited(_tts.setSpeechRate(0.45));
    WidgetsBinding.instance.addPostFrameCallback((_) => _askConsentAndBoot());
  }

  Future<void> _askConsentAndBoot() async {
    if (!mounted) return;
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) => AlertDialog(
        title: const Text('Camera and training notice'),
        content: const SingleChildScrollView(
          child: Text(
            'Practiqo is for skills practice only. It is not medical advice and does not replace an instructor or '
            'clinical judgment.\n\n'
            'The app estimates body pose from the camera. Landmark data is sent to Practiqo servers for real-time '
            'feedback and scoring (not full video by default).\n\n'
            'Tap “I agree” only if you consent to pose processing under your institution’s policies.',
          ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.pop(ctx, false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            onPressed: () => Navigator.pop(ctx, true),
            child: const Text('I agree'),
          ),
        ],
      ),
    );
    if (!mounted) return;
    if (ok != true) {
      Navigator.of(context).pop();
      return;
    }
    await _boot();
  }

  Future<void> _boot() async {
    try {
      setState(() => _status = 'Initializing…');
      final cams = await availableCameras();
      if (cams.isEmpty) {
        setState(() {
          _status = 'No camera found';
          _noCameraAvailable = true;
        });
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

  int _sevRank(String? s) {
    if (s == 'safety') return 3;
    if (s == 'warning') return 2;
    return 1;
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

    final ad = eng['angles_debug'];
    if (ad is Map) {
      final parts = ad.entries.map((e) => '${e.key}: ${e.value}').join(' · ');
      if (parts.isNotEmpty) {
        _anglesText = parts;
      }
    }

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
        final list = hints.whereType<Map>().map((x) => Map<String, dynamic>.from(x)).toList()
          ..sort((a, b) => _sevRank(b['severity'] as String?).compareTo(_sevRank(a['severity'] as String?)));
        Map<String, dynamic>? correction;
        for (final h in list) {
          if (h['kind'] == 'correction') {
            correction = h;
            break;
          }
        }
        final pick = correction ?? list.first;
        final m = pick['message'] as String?;
        if (m != null && m.isNotEmpty) {
          _liveLine = m;
          _liveSeverity = pick['severity'] as String? ?? 'info';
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
    final list = hints.whereType<Map>().map((x) => Map<String, dynamic>.from(x)).toList()
      ..sort((a, b) => _sevRank(b['severity'] as String?).compareTo(_sevRank(a['severity'] as String?)));
    final now = DateTime.now().millisecondsSinceEpoch;
    for (final h in list) {
      final voice = h['voice'] as String?;
      if (voice == null || voice.isEmpty) continue;
      final sev = h['severity'] as String?;
      final minGap = sev == 'safety' ? 2000 : 3800;
      if (now - _lastSpeakMs < minGap) continue;
      _lastSpeakMs = now;
      unawaited(_tts.speak(voice));
      break;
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
      if (poses.isEmpty) {
        if (mounted) setState(() => _normLandmarks = {});
        return;
      }
      final p = poses.first;
      final landmarks = <Map<String, dynamic>>[];
      final w = image.width.toDouble();
      final h = image.height.toDouble();
      final norm = <String, Offset>{};
      p.landmarks.forEach((type, lm) {
        landmarks.add({
          'type': type.name,
          'x': lm.x,
          'y': lm.y,
          'z': lm.z,
          'likelihood': lm.likelihood,
        });
        norm[type.name] = Offset(lm.x / w, lm.y / h);
      });
      if (mounted) setState(() => _normLandmarks = norm);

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

  String _noCameraHelpText() {
    if (kIsWeb) {
      return 'This build targets mobile; use the iOS or Android app with a camera.';
    }
    if (Platform.isIOS) {
      return 'The iOS Simulator often reports zero cameras, so live pose tracking cannot start here. '
          'Your API address (127.0.0.1) is correct for the simulator.\n\n'
          'Use a physical iPhone, or try Simulator → I/O → Camera / External Camera (or Continuity Camera) '
          'if your Xcode version offers it, then fully quit and relaunch the app.';
    }
    return 'No camera was detected. Grant camera permission in system settings, or use a device or '
        'Android emulator configured with a camera (e.g. virtual scene / webcam).';
  }

  Color _severityColor(BuildContext context) {
    switch (_liveSeverity) {
      case 'safety':
        return Colors.red.shade700;
      case 'warning':
        return Colors.orange.shade800;
      default:
        return Theme.of(context).colorScheme.primary;
    }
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
                  Material(
                    color: _severityColor(context).withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                    child: Padding(
                      padding: const EdgeInsets.all(10),
                      child: Row(
                        children: [
                          Icon(Icons.record_voice_over, size: 20, color: _severityColor(context)),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _liveLine!,
                              style: TextStyle(color: _severityColor(context), fontWeight: FontWeight.w600),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                if (_sessionState != null) Text('Session: $_sessionState', style: Theme.of(context).textTheme.labelSmall),
                if (_overallScore != null) Text('Score: $_overallScore ($_competency)'),
                if (_anglesText.isNotEmpty)
                  Text(_anglesText, style: Theme.of(context).textTheme.labelSmall?.copyWith(fontFamily: 'monospace')),
              ],
            ),
          ),
          Expanded(
            child: _noCameraAvailable
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(24),
                      child: Text(
                        _noCameraHelpText(),
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium,
                      ),
                    ),
                  )
                : cam != null && cam.value.isInitialized
                    ? Stack(
                        fit: StackFit.expand,
                        children: [
                          CameraPreview(cam),
                          CustomPaint(painter: PoseOverlayPainter(_normLandmarks)),
                        ],
                      )
                    : const Center(child: CircularProgressIndicator()),
          ),
        ],
      ),
    );
  }
}
