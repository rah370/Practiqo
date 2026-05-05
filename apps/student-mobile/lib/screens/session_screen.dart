import 'dart:async';
import 'dart:convert';
import 'dart:io' show Platform;

import 'package:camera/camera.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_tts/flutter_tts.dart';
import 'package:google_mlkit_pose_detection/google_mlkit_pose_detection.dart';

import '../api/session_api.dart';
import '../streaming/landmark_socket.dart';
import '../theme/practiqo_theme.dart';
import '../widgets/pose_overlay_painter.dart';
import '../widgets/practiqo_brand.dart';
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

  DateTime? _sessionStart;
  Timer? _uiTimer;
  bool _paused = false;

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
      _sessionStart = DateTime.now();
      _uiTimer?.cancel();
      _uiTimer = Timer.periodic(const Duration(seconds: 1), (_) {
        if (mounted) setState(() {});
      });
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
    if (_paused) return;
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

  String _elapsedMmSs() {
    final start = _sessionStart;
    if (start == null) return '00:00';
    final d = DateTime.now().difference(start);
    final m = d.inMinutes.remainder(99).toString().padLeft(2, '0');
    final s = d.inSeconds.remainder(60).toString().padLeft(2, '0');
    return '$m:$s';
  }

  Future<void> _confirmLeave() async {
    if (_sessionId == null) {
      if (mounted) Navigator.of(context).pop();
      return;
    }
    final leave = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Leave session?'),
        content: const Text('You can return from Practice anytime. End session saves a report.'),
        actions: [
          TextButton(onPressed: () => Navigator.pop(ctx, false), child: const Text('Stay')),
          FilledButton(onPressed: () => Navigator.pop(ctx, true), child: const Text('Leave')),
        ],
      ),
    );
    if (leave == true && mounted) Navigator.of(context).pop();
  }

  void _showHelp() {
    showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (ctx) => Padding(
        padding: const EdgeInsets.fromLTRB(24, 8, 24, 32),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text('Tips', style: TextStyle(fontWeight: FontWeight.w800, fontSize: 18)),
            const SizedBox(height: 12),
            const Text(
              '• Stay in frame so pose tracking can see you.\n'
              '• Follow voice and on-screen cues.\n'
              '• Pause if you need a break; landmarks pause sending while paused.\n'
              '• End session when you are done to view your report.',
            ),
            if (_anglesText.isNotEmpty) ...[
              const SizedBox(height: 16),
              Text(
                'Angles (debug)\n$_anglesText',
                style: const TextStyle(fontSize: 11, fontFamily: 'monospace', height: 1.3),
              ),
            ],
          ],
        ),
      ),
    );
  }

  @override
  void dispose() {
    _uiTimer?.cancel();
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
    final feedbackLine = _liveLine ??
        _instruction ??
        (_overallScore != null ? 'Current score: ${_overallScore!.toStringAsFixed(0)}${_competency != null ? ' ($_competency)' : ''}' : null) ??
        'Position yourself in frame. Live feedback will appear here.';
    return Scaffold(
      backgroundColor: PractiqoColors.primary,
      body: Column(
        children: [
          SafeArea(
            bottom: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(8, 4, 8, 8),
              child: Row(
                children: [
                  IconButton.filledTonal(
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.2),
                      foregroundColor: Colors.white,
                    ),
                    onPressed: _confirmLeave,
                    icon: const Icon(Icons.arrow_back_rounded),
                  ),
                  const Expanded(child: Center(child: PractiqoWordmark(compact: true))),
                  IconButton.filledTonal(
                    style: IconButton.styleFrom(
                      backgroundColor: Colors.white.withValues(alpha: 0.2),
                      foregroundColor: Colors.white,
                    ),
                    onPressed: _showHelp,
                    icon: const Icon(Icons.help_outline_rounded),
                  ),
                ],
              ),
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: Card(
              margin: EdgeInsets.zero,
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
                child: Row(
                  children: [
                    const Icon(Icons.hearing_outlined, color: PractiqoColors.primary, size: 22),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        _stepName != null ? 'Step: $_stepName' : _status,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 15),
                      ),
                    ),
                    Icon(Icons.timer_outlined, size: 18, color: PractiqoColors.textMuted.withValues(alpha: 0.9)),
                    const SizedBox(width: 4),
                    Text(
                      _elapsedMmSs(),
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Expanded(
            child: ClipRRect(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(20)),
              child: ColoredBox(
                color: Colors.black,
                child: _noCameraAvailable
                    ? Center(
                        child: Padding(
                          padding: const EdgeInsets.all(24),
                          child: Text(
                            _noCameraHelpText(),
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodyLarge?.copyWith(color: Colors.white70),
                          ),
                        ),
                      )
                    : cam != null && cam.value.isInitialized
                        ? Stack(
                            fit: StackFit.expand,
                            children: [
                              CameraPreview(cam),
                              if (!_paused) CustomPaint(painter: PoseOverlayPainter(_normLandmarks)),
                              Positioned(
                                top: 14,
                                left: 14,
                                child: _pill(
                                  label: 'LIVE',
                                  icon: Icons.fiber_manual_record,
                                  iconColor: PractiqoColors.green,
                                  fg: Colors.white,
                                  bg: Colors.black.withValues(alpha: 0.45),
                                ),
                              ),
                              Positioned(
                                top: 14,
                                right: 14,
                                child: _pill(
                                  label: 'AI listening',
                                  icon: Icons.graphic_eq_rounded,
                                  iconColor: Colors.white,
                                  fg: Colors.white,
                                  bg: Colors.black.withValues(alpha: 0.45),
                                ),
                              ),
                              ..._feedbackBadges(context),
                              if (_paused)
                                Container(
                                  color: Colors.black54,
                                  alignment: Alignment.center,
                                  child: const Text(
                                    'Paused',
                                    style: TextStyle(color: Colors.white, fontSize: 28, fontWeight: FontWeight.w800),
                                  ),
                                ),
                              Positioned(
                                left: 12,
                                right: 12,
                                bottom: 100,
                                child: _LiveFeedbackCard(
                                  text: feedbackLine,
                                  accent: _severityColor(context),
                                ),
                              ),
                            ],
                          )
                        : const Center(child: CircularProgressIndicator(color: Colors.white)),
              ),
            ),
          ),
          Container(
            width: double.infinity,
            color: Colors.black,
            padding: EdgeInsets.fromLTRB(16, 10, 16, MediaQuery.paddingOf(context).bottom + 12),
            child: Row(
              children: [
                Expanded(
                  child: FilledButton.tonal(
                    style: FilledButton.styleFrom(
                      backgroundColor: PractiqoColors.primaryLight.withValues(alpha: 0.35),
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: () => setState(() => _paused = !_paused),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(_paused ? Icons.play_arrow_rounded : Icons.pause_rounded),
                        const SizedBox(width: 8),
                        Text(_paused ? 'Resume' : 'Pause'),
                      ],
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: Colors.white,
                      foregroundColor: PractiqoColors.red,
                      padding: const EdgeInsets.symmetric(vertical: 16),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    onPressed: _sessionId == null ? null : _endSession,
                    child: const Row(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.stop_rounded),
                        SizedBox(width: 8),
                        Text('End session'),
                      ],
                    ),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }

  List<Widget> _feedbackBadges(BuildContext context) {
    final sev = _liveSeverity;
    return [
      Positioned(
        left: 16,
        top: 120,
        child: _hintBadge(
          'Correct hand position',
          Icons.check_rounded,
          PractiqoColors.green.withValues(alpha: 0.95),
          sev == 'info',
        ),
      ),
      Positioned(
        right: 16,
        top: 200,
        child: _hintBadge(
          'Hold steady',
          Icons.check_rounded,
          PractiqoColors.orange.withValues(alpha: 0.95),
          sev == 'warning',
        ),
      ),
      Positioned(
        left: 20,
        top: 260,
        child: _hintBadge(
          'Adjust angle',
          Icons.warning_amber_rounded,
          const Color(0xFFC62828),
          sev == 'safety',
        ),
      ),
    ];
  }

  static Widget _hintBadge(String text, IconData icon, Color color, bool emphasize) {
    return Opacity(
      opacity: emphasize ? 1 : 0.35,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        decoration: BoxDecoration(
          color: color.withValues(alpha: 0.2),
          borderRadius: BorderRadius.circular(12),
          border: Border.all(color: color.withValues(alpha: emphasize ? 0.9 : 0.3), width: emphasize ? 1.5 : 1),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 16, color: color),
            const SizedBox(width: 6),
            Text(
              text,
              style: TextStyle(color: color, fontWeight: FontWeight.w700, fontSize: 12),
            ),
          ],
        ),
      ),
    );
  }

  static Widget _pill({
    required String label,
    required IconData icon,
    required Color iconColor,
    required Color fg,
    required Color bg,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(color: bg, borderRadius: BorderRadius.circular(20)),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: iconColor),
          const SizedBox(width: 6),
          Text(label, style: TextStyle(color: fg, fontWeight: FontWeight.w700, fontSize: 12)),
        ],
      ),
    );
  }
}

class _LiveFeedbackCard extends StatelessWidget {
  const _LiveFeedbackCard({required this.text, required this.accent});

  final String text;
  final Color accent;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: Colors.black.withValues(alpha: 0.55),
          border: Border.all(color: Colors.white24),
        ),
        child: Row(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Icon(Icons.equalizer_rounded, color: accent, size: 26),
            const SizedBox(width: 12),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text(
                    'Live feedback',
                    style: TextStyle(color: Colors.white, fontWeight: FontWeight.w800, fontSize: 15),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    text,
                    style: TextStyle(color: Colors.white.withValues(alpha: 0.92), height: 1.35),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
