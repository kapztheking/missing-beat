import 'dart:convert';

import 'package:http/http.dart' as http;

Future<Object?> searchDeezerTracks(String query, {http.Client? client}) async {
  if (query.trim().isEmpty) return null;
  final uri = Uri.https('api.deezer.com', '/search', {
    'q': query,
    'limit': '8',
  });
  final httpClient = client ?? http.Client();
  final response =
      await httpClient.get(uri).timeout(const Duration(seconds: 4));
  if (response.statusCode != 200) return null;
  return jsonDecode(response.body);
}
