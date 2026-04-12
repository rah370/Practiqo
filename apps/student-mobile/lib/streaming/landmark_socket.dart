import 'dart:async';
import 'dart:convert';

import 'package:web_socket_channel/web_socket_channel.dart';

import '../auth/auth_token.dart';
import '../config.dart';

/// Sends batched pose landmarks (and empty hands placeholder) to FastAPI WebSocket.
class LandmarkSocket {
  LandmarkSocket(this.sessionId);

  final String sessionId;
  WebSocketChannel? _channel;

  void connect() {
    final uri = PractiqoConfig.wsLandmarksUri(sessionId, practiqoBearerToken());
    _channel = WebSocketChannel.connect(uri);
  }

  void sendLandmarks({
    required int timestampMs,
    required List<Map<String, dynamic>> poseLandmarks,
    List<dynamic> handsLandmarks = const [],
  }) {
    final ch = _channel;
    if (ch == null) return;
    ch.sink.add(
      jsonEncode({
        'type': 'landmarks',
        'timestamp_ms': timestampMs,
        'pose_landmarks': poseLandmarks,
        'hands_landmarks': handsLandmarks,
      }),
    );
  }

  Stream<dynamic>? get stream => _channel?.stream;

  Future<void> close() async {
    await _channel?.sink.close();
    _channel = null;
  }
}
