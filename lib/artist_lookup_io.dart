import 'dart:convert';

import 'package:http/http.dart' as http;

Future<String?> lookupDeezerArtistPhoto(String query,
    {http.Client? client}) async {
  if (query.isEmpty) return null;
  final uri =
      Uri.https('api.deezer.com', '/search/artist', {'q': query, 'limit': '1'});
  final httpClient = client ?? http.Client();
  final response =
      await httpClient.get(uri).timeout(const Duration(seconds: 4));
  if (response.statusCode != 200) return null;
  return pictureFromDeezerPayload(jsonDecode(response.body));
}

String? pictureFromDeezerPayload(Object? decoded) {
  if (decoded is! Map) return null;
  final data = decoded['data'];
  if (data is! List || data.isEmpty || data.first is! Map) return null;
  final first = Map<String, dynamic>.from(data.first as Map);
  final picture = (first['picture_xl'] ??
      first['picture_big'] ??
      first['picture_medium']) as String?;
  if (picture == null || picture.isEmpty) return null;
  return picture;
}
