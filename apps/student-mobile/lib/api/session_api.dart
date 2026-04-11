import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';

class SessionApi {
  SessionApi({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Map<String, String> get _headers {
    final h = <String, String>{'Content-Type': 'application/json'};
    if (PractiqoConfig.accessToken.isNotEmpty) {
      h['Authorization'] = 'Bearer ${PractiqoConfig.accessToken}';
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

  void close() => _client.close();
}
