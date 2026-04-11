import 'dart:convert';

import 'package:http/http.dart' as http;

import '../config.dart';

class MySessionsApi {
  MySessionsApi({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Map<String, String> get _headers {
    final h = <String, String>{'Content-Type': 'application/json'};
    if (PractiqoConfig.accessToken.isNotEmpty) {
      h['Authorization'] = 'Bearer ${PractiqoConfig.accessToken}';
    }
    return h;
  }

  Future<List<Map<String, dynamic>>> fetchMySessions() async {
    final res = await _client.get(PractiqoConfig.mySessionsUri, headers: _headers);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('sessions list failed: ${res.statusCode} ${res.body}');
    }
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final items = body['items'] as List<dynamic>? ?? [];
    return items.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  void close() => _client.close();
}
