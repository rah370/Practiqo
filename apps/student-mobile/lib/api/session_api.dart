import 'dart:convert';

import 'package:http/http.dart' as http;

import '../auth/auth_token.dart';
import '../config.dart';

class SessionApi {
  SessionApi({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Map<String, String> get _headers {
    final h = <String, String>{'Content-Type': 'application/json'};
    final t = practiqoBearerToken();
    if (t.isNotEmpty) {
      h['Authorization'] = 'Bearer $t';
    }
    return h;
  }

  Future<Map<String, dynamic>> startSession(String procedureId) async {
    final res = await _client.post(
      PractiqoConfig.sessionsStartUri,
      headers: _headers,
      body: jsonEncode({'procedure_id': procedureId}),
    );
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('start session failed: ${res.statusCode} ${res.body}');
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> completeSession(String sessionId) async {
    final uri = Uri.parse('${PractiqoConfig.apiBase}/sessions/$sessionId/complete');
    final res = await _client.post(uri, headers: _headers);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('complete session failed: ${res.statusCode} ${res.body}');
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  Future<Map<String, dynamic>> getReport(String sessionId) async {
    final uri = Uri.parse('${PractiqoConfig.apiBase}/sessions/$sessionId/report');
    final res = await _client.get(uri, headers: _headers);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('report failed: ${res.statusCode} ${res.body}');
    }
    return jsonDecode(res.body) as Map<String, dynamic>;
  }

  void close() => _client.close();
}
