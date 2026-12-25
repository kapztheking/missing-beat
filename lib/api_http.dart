import 'dart:convert';

import 'package:http/http.dart' as http;

Future<Map<String, dynamic>> apiRequest(
  String url, {
  Map<String, dynamic>? body,
  String? token,
}) async {
  final uri = Uri.parse(url);
  final headers = <String, String>{
    if (token != null) 'Authorization': 'Bearer $token',
    if (body != null) 'Content-Type': 'application/json',
  };
  final response = body == null
      ? await http.get(uri, headers: headers).timeout(const Duration(seconds: 8))
      : await http
          .post(uri, headers: headers, body: jsonEncode(body))
          .timeout(const Duration(seconds: 8));
  final data = jsonDecode(response.body) as Map<String, dynamic>;
  if (response.statusCode >= 400) {
    throw Exception(data['error'] ?? 'Request failed');
  }
  return data;
}
