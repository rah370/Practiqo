import 'dart:convert';

import 'package:http/http.dart' as http;

import '../auth/auth_token.dart';
import '../config.dart';

class ProceduresApi {
  ProceduresApi({http.Client? client}) : _client = client ?? http.Client();

  final http.Client _client;

  Map<String, String> get _headers {
    final h = <String, String>{'Content-Type': 'application/json'};
    final t = practiqoBearerToken();
    if (t.isNotEmpty) {
      h['Authorization'] = 'Bearer $t';
    }
    return h;
  }

  Future<List<Map<String, dynamic>>> fetchActiveProcedures() async {
    final uri = Uri.parse('${PractiqoConfig.apiBase}/procedures');
    final res = await _client.get(uri, headers: _headers);
    if (res.statusCode < 200 || res.statusCode >= 300) {
      throw Exception('procedures failed: ${res.statusCode} ${res.body}');
    }
    final body = jsonDecode(res.body) as Map<String, dynamic>;
    final items = body['items'] as List<dynamic>? ?? [];
    return items.map((e) => Map<String, dynamic>.from(e as Map)).toList();
  }

  void close() => _client.close();
}
